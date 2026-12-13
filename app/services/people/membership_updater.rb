# frozen_string_literal: true

require "ostruct"

module People
  # Corrects a mistake on the ongoing membership (type or dates). Never touches the payment or the member
  # number. To stop a membership: MembershipDeactivator, or PaymentCanceller when the sale itself was wrong.
  class MembershipUpdater
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :membership, :errors, :message, keyword_init: true)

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
        trace(target_membership, user)

        Result.new(
          success?: true,
          membership: target_membership,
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
      return if type.circus? || person.currently_active_contributions.none?

      raise I18n.t("services.errors.membership_correction.active_contributions")
    end

    # The membership keeps no history of its corrections: the log says who changed what (ids only).
    def trace(membership, user)
      changes = membership.saved_changes.slice("membership_type_id", "started_at", "ended_at")
      Rails.logger.info("[People::MembershipUpdater] membership=#{membership.id} user=#{user.id} changes=#{changes.to_json}") if changes.any?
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
