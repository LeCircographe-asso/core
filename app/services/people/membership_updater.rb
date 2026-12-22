# frozen_string_literal: true

require "ostruct"

module People
  # Corrects a mistake on the ongoing membership (type or dates). Never touches the payment. A corrected type
  # that changes the number's letter (C/U) gives a new member number, traced, as an upgrade does.
  # To stop a membership: MembershipDeactivator, or PaymentCanceller when the sale itself was wrong.
  class MembershipUpdater
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :membership, :new_member_number, :errors, :message, keyword_init: true)

    attr_accessor :membership

    attribute :membership_id, :integer
    attribute :membership_type_id, :integer
    attribute :started_at, :date
    attribute :ended_at, :date
    attribute :updated_by_id, :integer

    validates :membership_type_id, presence: true
    validate :membership_presence

    # What can be chosen: the types sold to this person, and the one they have (maybe no longer sold).
    def self.types_for(person, membership)
      [ membership.membership_type, *MembershipType.available_for(person).by_price ].uniq
    end

    def call
      return failure(I18n.t("services.validation.invalid_data"), errors.full_messages) unless valid?

      target_membership = membership || Membership.find(membership_id)
      membership_type = MembershipType.find(membership_type_id)
      user = resolve_user

      return failure(I18n.t("services.errors.insufficient_permissions.membership_update")) unless can_update?(user)

      ActiveRecord::Base.transaction do
        target_membership.lock!
        target_membership.assign_attributes(
          membership_type: membership_type,
          started_at: started_at || target_membership.started_at,
          ended_at: ended_at || target_membership.ended_at
        )
        check_dates!(target_membership)
        check_type!(target_membership) if target_membership.membership_type_id_changed?
        target_membership.save!
        new_member_number = match_member_number!(target_membership, user) if target_membership.saved_change_to_membership_type_id?
        trace(target_membership, user)

        Result.new(
          success?: true,
          membership: target_membership,
          new_member_number: new_member_number,
          errors: [],
          message: I18n.t("services.success.membership_updated")
        )
      end
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::MembershipUpdater] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    private

    def check_dates!(membership)
      unless membership.started_at <= Date.current && membership.ended_at >= Date.current
        raise I18n.t("services.errors.membership_correction.dates")
      end
      return unless membership.started_at_changed? || membership.ended_at_changed?

      other = membership.person.memberships.active.where.not(id: membership.id)
                        .find_by("started_at <= ? AND ended_at >= ?", membership.ended_at, membership.started_at)
      return unless other

      raise I18n.t("services.errors.membership_correction.overlap", from: I18n.l(other.started_at.to_date), to: I18n.l(other.ended_at.to_date))
    end

    def check_type!(membership)
      person = membership.person
      type = membership.membership_type
      unless MembershipType.available_for(person).exists?(type.id)
        raise I18n.t("services.errors.membership_correction.type_not_sold", type: type.name, name: person.full_name)
      end

      MembershipRequirements.validate!(person, type)
      return if type.opens_training? || person.currently_active_contributions.none?

      raise I18n.t("services.errors.membership_correction.active_contributions")
    end

    # YYTNNN: the letter says Circus (C) or Basic (U). Returns the new number, or nil when it did not change.
    def match_member_number!(membership, user)
      person = membership.person
      wanted = membership.membership_type.number_type
      current_code = MemberNumbers::Policy.parse(person.member_number)&.dig(:type_code)
      return if current_code.nil? || current_code == MemberNumbers::Policy.type_code_for(wanted)

      # Dans l'année où l'adhésion commence : l'historique et l'export rangent les numéros par cycle.
      MemberNumbers.reissue!(person, membership_type: wanted, recorded_by: user, year: membership.started_at.year,
                                     reason: "Correction du type d'adhésion (#{membership.membership_type.name})")
    end

    # The membership keeps no history of its corrections: the journal says who changed what (before → after).
    def trace(membership, user)
      changes = membership.saved_changes.slice("membership_type_id", "started_at", "ended_at")
      return if changes.empty?

      ActiveSupport::Notifications.instrument("membership.corrected", person_id: membership.person_id, updated_by_id: user.id,
                                                                      membership_id: membership.id, changes: changes)
    end

    def resolve_user
      return @user if defined?(@user)

      if updated_by_id.present?
        @user = User.find(updated_by_id)
      elsif Current.respond_to?(:user) && Current.user.present?
        @user = Current.user
      else
        raise "An updated_by user is required to update a membership"
      end
    end

    def can_update?(user)
      user.can?("memberships.correct")
    end

    def membership_presence
      errors.add(:membership_id, :blank) if membership.nil? && membership_id.blank?
    end

    def failure(message, error_list = nil)
      Result.new(
        success?: false,
        membership: nil,
        errors: Array(error_list || message),
        message: message
      )
    end
  end
end
