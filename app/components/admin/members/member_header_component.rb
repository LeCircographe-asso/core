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

      Fact = Struct.new(:label, :value, :detail, :warning)

      # Where the person stands today, as two labelled facts under the name: the answer first
      # (until when, how many sessions), the name of the price or formula as a detail.
      def standing
        [ membership_fact, contribution_fact ].compact
      end

      def membership_fact
        membership = person.current_membership
        return unless membership # the status badge already says « Jamais adhéré » or « Expirée »

        # The badge above already names the membership (« Adhérent Cirque »): only the rate is added here.
        rate = membership.membership_type.rate
        Fact.new(i18n(:membership), i18n(:until, date: l(membership.ended_at)), (i18n(:rate, name: rate.name.downcase) if rate),
                 person.membership_renewal_date.present?)
      end

      def contribution_fact
        contribution = person.usable_contributions.detect(&:can_use?)
        if contribution.nil?
          return (Fact.new(i18n(:contribution), i18n(:none_usable), nil, true) if person.can_buy_contribution_formulas?)
        end

        name = contribution.contribution_formula.name
        if contribution.has_session_limit?
          Fact.new(i18n(:contribution), i18n(:sessions_left, count: contribution.sessions_remaining), name, contribution.sessions_remaining <= 1)
        else
          Fact.new(i18n(:contribution), name, (i18n(:until, date: l(contribution.expires_at.to_date)) if contribution.expires_at), false)
        end
      end

      def i18n(key, **)
        t("admin.members.member_header.#{key}", **)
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
