# frozen_string_literal: true

module Admin
  module Members
    class MemberHeaderComponent < ViewComponent::Base
      def initialize(user:, person:, is_person_without_user: false, is_deleted: false, current_user: nil)
        @user = user
        @person = person
        @is_person_without_user = is_person_without_user
        @is_deleted = is_deleted
        @current_user = current_user
      end

      private

      attr_reader :user, :person, :is_person_without_user, :is_deleted, :current_user

      def user_name
        person.full_name.presence || "Adhérent ##{person.id}"
      end

      def user_email
        user&.email_address || person.email
      end

      # Where the person stands today, in the words of the till (Admin::FrontDesk::CartRowComponent).
      def standing
        scope = Admin::FrontDesk::CartRowComponent::I18N_SCOPE
        membership = person.current_membership
        contribution = person.usable_contributions.detect(&:can_use?)
        [
          # Without a membership the status badge already says so (one status only).
          (t("#{scope}.membership_until", name: membership.membership_type.name, date: l(membership.ended_at)) if membership),
          (contribution_summary(contribution, scope) if contribution),
          (t("#{scope}.no_usable_contribution") if contribution.nil? && person.can_buy_contribution_formulas?)
        ].compact
      end

      def contribution_summary(contribution, scope)
        name = contribution.contribution_formula.name
        return name unless contribution.has_session_limit?

        t("#{scope}.sessions_left", name: name, count: contribution.sessions_remaining)
      end

      # Source unique : Roleable#avatar_filename / #avatar_alt (User).
      def avatar_image
        user&.avatar_filename || Roleable::DEFAULT_AVATAR.first
      end

      def avatar_alt
        user&.avatar_alt || Roleable::DEFAULT_AVATAR.last
      end

      def crown?
        user&.super_admin? || false
      end
    end
  end
end
