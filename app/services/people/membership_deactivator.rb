# frozen_string_literal: true

require "ostruct"

module People
  class MembershipDeactivator
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :membership, :errors, :message, keyword_init: true)

    attr_accessor :membership

    attribute :membership_id, :integer
    attribute :deactivated_by_id, :integer
    attribute :reason, :string

    validates :reason, presence: true
    validate :membership_presence

    def call
      return failure(I18n.t("services.validation.invalid_data"), errors.full_messages) unless valid?

      target_membership = membership || Membership.find(membership_id)
      user = resolve_user

      return failure(I18n.t("services.errors.insufficient_permissions.membership_deactivate")) unless can_deactivate?(user)

      ActiveRecord::Base.transaction do
        target_membership.update!(status: :inactive)
        ActiveSupport::Notifications.instrument("membership.stopped", person_id: target_membership.person_id, updated_by_id: user.id,
                                                                      membership_id: target_membership.id)

        Result.new(
          success?: true,
          membership: target_membership,
          errors: [],
          message: I18n.t("services.success.membership_deactivated")
        )
      end
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::MembershipDeactivator] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    private

    def resolve_user
      return @user if defined?(@user)

      if deactivated_by_id.present?
        @user = User.find(deactivated_by_id)
      elsif Current.respond_to?(:user) && Current.user.present?
        @user = Current.user
      else
        raise "A deactivated_by user is required to deactivate a membership"
      end
    end

    def can_deactivate?(user)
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
