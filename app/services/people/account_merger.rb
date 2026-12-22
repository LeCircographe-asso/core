# frozen_string_literal: true

require "ostruct"

module People
  class AccountMerger
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :source_person, :target_person, :errors, :message, keyword_init: true)

    FILLED_WHEN_BLANK = %w[
      email phone birth_date member_number address zip_code town country occupation specialty
      emergency_contact_name emergency_contact_phone notes
      reduced_rate_eligible reduced_rate_reason reduced_rate_proof
    ].freeze

    attr_accessor :source_person, :target_person

    attribute :source_person_id, :integer
    attribute :target_person_id, :integer
    attribute :actor_id, :integer
    attribute :merge_type, :string, default: "manual"

    validates :source_person_id, presence: true, unless: -> { source_person.present? }
    validates :target_person_id, presence: true, unless: -> { target_person.present? }

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      source = resolve_source_person
      target = resolve_target_person

      return failure(I18n.t("services.errors.same_person")) if source == target

      account_problem = account_message(source, target)
      return failure(account_problem) if account_problem

      ActiveRecord::Base.transaction do
        merge_memberships(source, target)
        merge_payments(source, target)
        merge_contributions(source, target)
        merge_attendances(source, target)
        merge_newsletter(source, target)
        merge_member_number_histories(source, target)
        merge_traces(source, target)

        # The unique values (email, phone, member number) are free once the source is gone.
        attributes = attributes_to_take(source, target)
        source.reload.destroy!
        target.reload.update!(attributes) if attributes.any?

        instrument_success(source, target)

        broadcast_merged_profile(target)
        success(source_person: source, target_person: target)
      end
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::AccountMerger] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    private

    def resolve_source_person
      return source_person if source_person.present?

      Person.find(source_person_id)
    end

    def resolve_target_person
      return target_person if target_person.present?

      Person.find(target_person_id)
    end

    def merge_memberships(source, target)
      transfer_relation(source.memberships, target.id)
      keep_one_running_membership(target)
    end

    def merge_payments(source, target)
      transfer_relation(source.payments, target.id)
      transfer_relation(PaymentLine.where(person_id: source.id), target.id)
    end

    def merge_contributions(source, target)
      transfer_relation(source.contributions, target.id)
      set_packs_aside(target)
    end

    # Same rule as an upgrade (People::ContributionUpgrader): a pack does not run next to a formula
    # with a duration. It is set aside, its sessions kept, and given back when the formula ends
    # (SuspendedPacksReturnJob). Without this a check-in would use the pack first.
    def set_packs_aside(target)
      active = target.contributions.currently_active.includes(:contribution_formula).to_a
      covering = active.reject(&:pack?).max_by { |contribution| contribution.contribution_formula.length_in_days }
      return unless covering

      active.select(&:pack?).each { |pack| pack.suspend!(reason: "Fusion de fiches : #{covering.contribution_formula.name} en cours") }
    end

    def merge_attendances(source, target)
      source.attendances.each { |attendance| drop_double_attendance(attendance, target) }
      transfer_relation(Attendance.where(person_id: source.id), target.id)
    end

    # One membership covers today: the highest rank wins (Circus over Basic), then the one ending last. The others become
    # inactive, as in an upgrade. A membership already sold for later stays as it is.
    def keep_one_running_membership(target)
      ongoing = target.memberships.ongoing.includes(membership_type: :membership_category).to_a
      kept = ongoing.max_by { |membership| [ membership.membership_type.membership_category.rank, membership.ended_at ] }

      (ongoing - [ kept ]).each { |membership| membership.update!(status: :inactive) }
    end

    # Both records checked in for the same training or event: one person came once. The attendance that
    # used a contribution stays; a session used by the dropped one is given back.
    def drop_double_attendance(attendance, target)
      same_day = target.attendances.where(date: attendance.date, list_type: attendance.list_type)
      same_day = same_day.where(attendance_list_id: attendance.attendance_list_id) unless attendance.at_training?
      twin = same_day.first
      return unless twin

      dropped = twin.contribution_id.nil? && attendance.contribution_id ? twin : attendance
      contribution = dropped.contribution
      dropped.destroy!
      contribution&.refund_session!
    end

    def merge_newsletter(source, target)
      return if source.newsletter_subscriber.blank?

      subscriber = source.newsletter_subscriber
      subscriber.update!(person: target)
    end

    def merge_member_number_histories(source, target)
      # rubocop:disable Rails/SkipsModelValidations
      source.member_number_histories.current.update_all(replaced_at: Time.current) if target.member_number.present?
      # rubocop:enable Rails/SkipsModelValidations
      transfer_relation(source.member_number_histories, target.id)
    end

    # Messages, bug reports and import lines stay attached to the person who remains.
    def merge_traces(source, target)
      [ ContactMessage, BugReport, ImportRow, JournalEntry ].each { |model| transfer_relation(model.where(person_id: source.id), target.id) }

      ImportRow.rejected.find_each do |row|
        next unless row.conflicting_person_ids.include?(source.id)

        row.update!(conflicting_person_ids: row.conflicting_person_ids.map { |id| id == source.id ? target.id : id }.uniq)
      end
    end

    # A login belongs to one record: the one with an account is the one to keep.
    def account_message(source, target)
      return unless source.user

      key = target.user ? "merge_two_accounts" : "merge_source_has_account"
      I18n.t("services.errors.#{key}", name: source.full_name)
    end

    # What the kept record does not know yet. What it already has is never replaced.
    def attributes_to_take(source, target)
      attrs = FILLED_WHEN_BLANK.select { |name| target[name].blank? && source[name].present? }
                               .index_with { |name| source[name] }
      attrs["email"] = source.email if source.email.present? && target_email_is_auth_placeholder?(target)
      attrs["first_name"] = source.first_name if should_replace_identity_value?(target.first_name) && source.first_name.present?
      attrs["last_name"] = source.last_name if should_replace_identity_value?(target.last_name) && source.last_name.present?
      attrs
    end

    def should_replace_identity_value?(value)
      value.blank? || value.in?(%w[Web User])
    end

    def target_email_is_auth_placeholder?(target)
      target.user.present? && target.email.present? && target.email.casecmp?(target.user.email_address.to_s)
    end

    # Intentional batch reassignment for large merges.
    # Bypasses callbacks deliberately to avoid N callbacks per row.
    # broadcast_merged_profile re-syncs the target's profile after commit.
    def transfer_relation(relation_scope, target_person_id)
      # rubocop:disable Rails/SkipsModelValidations
      relation_scope.update_all(person_id: target_person_id)
      # rubocop:enable Rails/SkipsModelValidations
    end

    def broadcast_merged_profile(target)
      target_reloaded = target.reload
      Turbo::StreamsChannel.broadcast_replace_to(
        target_reloaded,
        target: "membership-status-#{target_reloaded.id}",
        partial: "shared/member_card",
        locals: { person: target_reloaded }
      )
      Turbo::StreamsChannel.broadcast_replace_to(
        target_reloaded,
        target: "recent-payments-#{target_reloaded.id}",
        partial: "shared/recent_payments_list",
        locals: { person: target_reloaded }
      )
      Turbo::StreamsChannel.broadcast_replace_to(
        "admin:dashboard",
        target: "dashboard-stats-bar",
        partial: "admin/dashboard/stats_bar",
        locals: { stats: Admin::DashboardStatsBuilder.call }
      )
      BroadcastsRecentActivity.signal
    end

    def instrument_success(source, target)
      ActiveSupport::Notifications.instrument(
        "people.account_merged",
        source_person_id: source.id,
        target_person_id: target.id,
        actor_id: actor_id,
        merge_type: merge_type
      )
    end

    def success(source_person:, target_person:)
      Result.new(success?: true, source_person: source_person, target_person: target_person, errors: [], message: "Accounts merged successfully")
    end

    def failure(message, errors = nil)
      Result.new(success?: false, source_person: nil, target_person: nil, errors: Array(errors || message), message: message)
    end
  end
end
