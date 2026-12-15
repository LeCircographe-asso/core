# frozen_string_literal: true

module Admin
  module Members
    class MembershipDisplayComponent < ViewComponent::Base
      def initialize(person:, current_user:)
        @person = person
        @current_user = current_user
      end

      private

      attr_reader :person, :current_user

      def can_correct?
        has_active_membership? && current_user.can?("memberships.correct")
      end

      # Adhésions dont personne n'a enregistré le paiement : l'admin le complète, même pour une année passée.
      def unpaid_memberships
        return [] unless current_user.can?("payments.correct")

        @unpaid_memberships ||= person.memberships.without_payment.includes(:membership_type).order(:started_at).to_a
      end

      def current_membership
        @current_membership ||= person.current_membership
      end

      def has_active_membership?
        current_membership.present?
      end

      def most_recent_membership
        @most_recent_membership ||= person.most_recent_membership
      end

      def has_lapsed_membership?
        current_membership.blank? && most_recent_membership.present?
      end

      # Stopped by hand, or with its payment: its end date is still to come.
      def stopped_early?
        most_recent_membership.inactive? && !most_recent_membership.expired_by_date?
      end

      def membership_type_name
        current_membership&.membership_type&.name
      end

      def membership_price
        current_membership&.membership_type&.price_euros
      end

      def membership_start_date
        current_membership&.started_at&.strftime("%d/%m/%Y")
      end

      def membership_end_date
        current_membership&.ended_at&.strftime("%d/%m/%Y")
      end

      def is_circus_member?
        current_membership&.membership_type&.circus?
      end

      def can_purchase_contributions?
        is_circus_member?
      end

      def contribution_formulas
        @contribution_formulas ||= ContributionFormula.for_circus_members
      end
    end
  end
end
