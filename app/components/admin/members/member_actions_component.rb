# frozen_string_literal: true

module Admin
  module Members
    class MemberActionsComponent < ViewComponent::Base
      # Full-width, stacked buttons on a phone; side by side from sm up.
      BUTTON = "inline-flex w-full items-center justify-center px-4 py-2 border rounded-md shadow-sm text-sm font-medium sm:w-auto " \
               "focus:outline-none focus:ring-2 focus:ring-offset-2"
      PRIMARY_BUTTON = "#{BUTTON} border-transparent text-white bg-brand-primary hover:bg-brand-primary-dark focus:ring-brand-accent"
      ACCENT_BUTTON = "#{BUTTON} border-transparent text-white bg-brand-accent hover:bg-brand-accent-dark focus:ring-brand-accent"
      GREEN_BUTTON = "#{BUTTON} border-transparent text-white bg-green-600 hover:bg-green-700 focus:ring-green-500"
      OUTLINE_BUTTON = "#{BUTTON} border-brand-primary font-semibold text-brand-primary bg-white hover:bg-brand-primary/10 focus:ring-brand-accent"

      def initialize(person:, current_user:, is_deleted: false)
        @person = person
        @is_deleted = is_deleted
        @current_user = current_user
      end

      private

      attr_reader :person, :is_deleted, :current_user

      def i18n(key, **)
        t("admin.members.member_actions.#{key}", **)
      end

      def user
        person.user
      end

      def primary_actions
        return [] if is_deleted

        [
          front_desk_action,
          membership_action,
          *contribution_actions,
          attendance_action,
          (invite_account_action if user.nil?)
        ].compact
      end

      # What is not possible yet and why: plain text, not a greyed-out button.
      def unavailable_notes
        return [] if is_deleted

        [
          (i18n(:contribution_needs_circus) unless person.can_buy_contribution_formulas?),
          (i18n(:invitation_needs_email) if user.nil? && person.email.blank? && current_user.can?("accounts.invite"))
        ].compact
      end

      def secondary_actions
        return [] if is_deleted

        [
          edit_information_action,
          payment_history_action,
          make_donation_action
        ].compact
      end

      def membership_action
        current_membership = person.current_membership

        if current_membership.nil?
          link_to i18n(:add_membership), new_admin_member_membership_path(person), class: PRIMARY_BUTTON
        elsif current_membership.membership_type.basic?
          link_to i18n(:upgrade_to_circus), new_admin_member_membership_path(person, upgrade: true), class: PRIMARY_BUTTON
        elsif current_membership.membership_type.circus?
          # Adhésion active et pas encore proche de l'expiration : rien à faire ici,
          # l'onglet "Adhésion" juste au-dessus donne déjà accès aux détails — pas
          # besoin d'un bouton qui ferait doublon avec ce clic.
          if current_membership.expiring_soon?
            link_to i18n(:renew_membership), new_admin_member_membership_path(person), class: PRIMARY_BUTTON
          end
        else
          link_to i18n(:renew_membership), new_admin_member_membership_path(person), class: PRIMARY_BUTTON
        end
      end

      def contribution_actions
        return [] unless person.can_buy_contribution_formulas?

        [ view_contribution_action, link_to(contribution_action_label, new_admin_contribution_path(person_id: person.id), class: PRIMARY_BUTTON) ].compact
      end

      # Active contributions are listed in the « Adhésion » tab.
      def view_contribution_action
        active_contribution = person.contributions.currently_active.first
        return unless active_contribution

        label = i18n(:view_contribution)
        if active_contribution.contribution_formula.duration == "pack10"
          remaining = active_contribution.remaining_entries.to_i
          label = i18n(:view_contribution_remaining, count: remaining) if remaining.positive?
        end
        link_to label, admin_member_path(person, anchor: "membership"), class: PRIMARY_BUTTON
      end

      # Passage complet (adhésion + cotisation + don + présence, un seul paiement) avec cette personne dans le panier.
      def front_desk_action
        return unless current_user.can?("sales.record")

        link_to t("admin.front_desks.show.checkout_member"), helpers.admin_front_desk_path(person_id: person.id),
                class: OUTLINE_BUTTON
      end

      def attendance_action
        return unless person.can_buy_contribution_formulas? || person.basic_visitor?

        link_to i18n(:mark_present), new_admin_member_attendance_path(person),
                class: GREEN_BUTTON,
                data: { turbo_frame: "attendance-frame-#{person.id}" }
      end

      # Lien « Activer mon espace » envoyé à l'email de la fiche (docs/domain/happy_path_flows.md §9).
      def invite_account_action
        return unless current_user.can?("accounts.invite") && person.email.present?

        sent_at = person.account_invitation_sent_at
        button = helpers.button_to(
          i18n(sent_at ? :reinvite_account : :invite_account),
          helpers.invite_account_admin_member_path(person),
          method: :post,
          form: { class: "w-full sm:w-auto", data: { turbo_confirm: i18n(:invite_account_confirm, name: person.full_name, email: person.email) } },
          class: ACCENT_BUTTON
        )
        return button unless sent_at

        helpers.safe_join([ button, content_tag(:span, i18n(:invitation_sent_on, date: l(sent_at.to_date, format: :long)),
                                                class: "self-center text-xs text-gray-500") ], " ")
      end

      def edit_information_action
        link_to i18n(:edit_information),
                edit_admin_member_profile_path(person),
                class: "touch-target text-brand-primary hover:text-brand-primary-dark hover:underline"
      end

      def payment_history_action
        link_to i18n(:payment_history),
                admin_payments_path(person_id: person.id),
                class: "touch-target text-brand-primary hover:text-brand-primary-dark hover:underline"
      end

      def make_donation_action
        link_to i18n(:make_donation),
                new_admin_donation_path(person_id: person.id),
                class: "touch-target text-brand-primary hover:text-brand-primary-dark hover:underline"
      end

      def restore_user_form
        return unless current_user.can?("members.restore")

        form_tag restore_admin_member_path(person), method: :post, class: "flex items-center" do
          submit_tag(i18n(:restore_user),
                     class: GREEN_BUTTON)
        end
      end

      def delete_action
        if user.nil?
          return unless current_user.can?("members.archive")
        else
          return unless current_user.has_higher_permissions?(user)
        end

        if person.has_financial_data?
          return content_tag(:span,
                             i18n(:delete_blocked),
                             class: "self-center text-gray-500 text-sm italic",
                             title: i18n(:delete_blocked_hint))
        end

        button_to i18n(:delete),
                  admin_member_path(person),
                  method: :delete,
                  form: { data: { turbo_confirm: i18n(:delete_confirm) } },
                  class: "text-red-600 hover:text-red-800 hover:underline bg-transparent border-none cursor-pointer"
      end

      def contribution_action_label
        active_contribution = person.contributions.currently_active.first
        return i18n(:buy_contribution) unless active_contribution
        return i18n(:manage_contributions) unless active_contribution.contribution_formula.duration == "pack10"

        remaining = active_contribution.remaining_entries.to_i
        return i18n(:manage_contributions) unless remaining.positive?

        i18n(:manage_contributions_remaining, count: remaining)
      end
    end
  end
end
