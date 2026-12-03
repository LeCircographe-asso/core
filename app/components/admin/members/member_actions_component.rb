# frozen_string_literal: true

module Admin
  module Members
    class MemberActionsComponent < ViewComponent::Base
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
          contribution_action,
          attendance_action,
          (invite_account_action if user.nil?)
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

        btn_class = "inline-flex items-center px-4 py-2 border border-transparent rounded-md shadow-sm text-sm font-medium text-white bg-brand-primary hover:bg-brand-primary-dark focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-brand-accent"

        if current_membership.nil?
          link_to i18n(:add_membership), new_admin_member_membership_path(person), class: btn_class
        elsif current_membership.membership_type.basic?
          link_to i18n(:upgrade_to_circus), new_admin_member_membership_path(person, upgrade: true), class: btn_class
        elsif current_membership.membership_type.circus?
          # Adhésion active et pas encore proche de l'expiration : rien à faire ici,
          # l'onglet "Adhésion" juste au-dessus donne déjà accès aux détails — pas
          # besoin d'un bouton qui ferait doublon avec ce clic.
          if current_membership.expiring_soon?
            link_to i18n(:renew_membership), new_admin_member_membership_path(person), class: btn_class
          end
        else
          link_to i18n(:renew_membership), new_admin_member_membership_path(person), class: btn_class
        end
      end

      def contribution_action
        current_membership = person.current_membership
        btn_class = "inline-flex items-center px-4 py-2 border border-transparent rounded-md shadow-sm text-sm font-medium text-white bg-brand-primary hover:bg-brand-primary-dark focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-brand-accent"
        disabled_class = "inline-flex items-center px-4 py-2 border border-gray-300 rounded-md shadow-sm text-sm font-medium text-gray-500 bg-gray-100"

        if current_membership.nil?
          content_tag :span, i18n(:membership_required), class: disabled_class
        elsif current_membership.membership_type.basic?
          content_tag :span, i18n(:basic_membership), class: disabled_class
        elsif current_membership.membership_type.circus?
          active_contribution = person.contributions.currently_active.first
          links = []
          if active_contribution
            label = i18n(:view_contribution)
            if active_contribution.contribution_formula.duration == "pack10"
              remaining = active_contribution.remaining_entries.to_i
              label = i18n(:view_contribution_remaining, count: remaining) if remaining.positive?
            end
            links << link_to(label, "#{admin_member_path(person)}#payments", class: "#{btn_class} mr-2")
          end
          links << link_to(contribution_action_label, new_admin_contribution_path(person_id: person.id), class: btn_class)
          helpers.safe_join(links)
        else
          content_tag :span, i18n(:not_applicable), class: disabled_class
        end
      end

      # Passage complet (adhésion + cotisation + don + présence, un seul paiement) avec cette personne dans le panier.
      def front_desk_action
        return unless current_user.can?("sales.record")

        link_to t("admin.front_desks.show.checkout_member"), helpers.admin_front_desk_path(person_id: person.id),
                class: "inline-flex items-center px-4 py-2 border border-brand-primary rounded-md shadow-sm text-sm font-semibold text-brand-primary bg-white hover:bg-brand-primary/10"
      end

      def attendance_action
        return unless person.can_buy_contribution_formulas?

        btn_class = "inline-flex items-center px-4 py-2 border border-transparent rounded-md shadow-sm text-sm font-medium text-white bg-green-600 hover:bg-green-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-green-500"

        link_to i18n(:mark_present), new_admin_member_attendance_path(person),
                class: btn_class,
                data: { turbo_frame: "attendance-frame-#{person.id}" }
      end

      # Lien « Activer mon espace » envoyé à l'email de la fiche (docs/domain/happy_path_flows.md §9).
      def invite_account_action
        return unless current_user.can?("accounts.invite")

        if person.email.present?
          sent_at = person.account_invitation_sent_at
          button = helpers.button_to(
            i18n(sent_at ? :reinvite_account : :invite_account),
            helpers.invite_account_admin_member_path(person),
            method: :post,
            form: { data: { turbo_confirm: i18n(:invite_account_confirm, name: person.full_name, email: person.email) } },
            class: "inline-flex items-center px-4 py-2 border border-transparent rounded-md shadow-sm text-sm font-medium text-white bg-brand-accent hover:bg-[#4c2d8a] focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-brand-accent"
          )
          return button unless sent_at

          helpers.safe_join([ button, content_tag(:span, i18n(:invitation_sent_on, date: l(sent_at.to_date, format: :long)),
                                                  class: "self-center text-xs text-gray-500") ], " ")
        else
          content_tag :span,
                      i18n(:web_account_email_required),
                      class: "inline-flex items-center px-4 py-2 border border-gray-300 rounded-md shadow-sm text-sm font-medium text-gray-400 bg-gray-50 cursor-not-allowed",
                      title: i18n(:web_account_email_required_hint)
        end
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
          email_field_tag(:email_address, "", placeholder: i18n(:new_email_placeholder), required: true,
                                              class: "border border-gray-300 rounded-md px-3 py-2 shadow-sm focus:outline-none focus:ring-brand-accent focus:border-brand-accent sm:text-sm mr-2") +
            submit_tag(i18n(:restore_user),
                       class: "inline-flex items-center px-4 py-2 border border-transparent rounded-md shadow-sm text-sm font-medium text-white bg-green-600 hover:bg-green-700 focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-green-500")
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
                             class: "text-gray-400 text-sm italic cursor-not-allowed",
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
