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
          view_contribution_action,
          attendance_action,
          (invite_account_action if user.nil?)
        ].compact
      end

      # What is to be done, or not possible yet and why: plain text, not a greyed-out button.
      def notes
        return [] if is_deleted

        renewal_date = person.membership_renewal_date
        [
          (i18n(:renewal_due, date: l(renewal_date - 1.day)) if renewal_date),
          (i18n(:no_usable_contribution) if contribution_missing?),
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

      # Active contributions are listed in the « Adhésion » tab.
      def view_contribution_action
        active_contribution = person.contributions.currently_active.first
        return unless active_contribution

        label = i18n(:view_contribution)
        if active_contribution.pack?
          remaining = active_contribution.remaining_entries.to_i
          label = i18n(:view_contribution_remaining, count: remaining) if remaining.positive?
        end
        link_to label, admin_member_path(person, anchor: "membership"), class: OUTLINE_BUTTON
      end

      # Seule façon de vendre : le passage (adhésion, cotisation, don, présence, un seul paiement), avec
      # cette personne déjà dans le panier.
      def front_desk_action
        return unless current_user.can?("sales.record")

        link_to t("admin.front_desks.show.checkout_member"), helpers.admin_front_desk_path(person_id: person.id),
                class: PRIMARY_BUTTON
      end

      # Un seul appui quand il n'y a rien à vendre ni à choisir ; sinon (cotisation, carnet prêté) c'est l'accueil.
      def attendance_action
        return unless current_user.can?("attendances.manage") && visit.ready_to_check_in?(person)

        contribution = visit.own_contribution(person)
        confirm = i18n(:mark_present_confirm, count: contribution.sessions_remaining - 1) if contribution&.has_session_limit?
        helpers.button_to i18n(:mark_present), helpers.admin_member_attendances_path(person),
                          form: { class: "w-full sm:w-auto", data: { turbo_confirm: confirm }.compact },
                          class: GREEN_BUTTON
      end

      def contribution_missing?
        person.can_buy_contribution_formulas? && !visit.present?(person) && visit.own_contribution(person).nil?
      end

      def visit
        @visit ||= ::FrontDesk::TrainingVisit.new
      end

      def invitation_email
        helpers.contact_details_visible? ? person.email : helpers.masked_email(person.email)
      end

      # Lien « Activer mon espace » envoyé à l'email de la fiche (docs/domain/happy_path_flows.md §9).
      def invite_account_action
        return unless current_user.can?("accounts.invite") && person.email.present?

        sent_at = person.account_invitation_sent_at
        button = helpers.button_to(
          i18n(sent_at ? :reinvite_account : :invite_account),
          helpers.invite_account_admin_member_path(person),
          method: :post,
          form: { class: "w-full sm:w-auto", data: { turbo_confirm: i18n(:invite_account_confirm, name: person.full_name, email: invitation_email) } },
          class: ACCENT_BUTTON
        )
        return button unless sent_at

        helpers.safe_join([ button, content_tag(:span, i18n(:invitation_sent_on, date: l(sent_at.to_date, format: :long)),
                                                class: "self-center text-xs text-gray-500") ], " ")
      end

      def edit_information_action
        link_to safe_join([ helpers.tag.i(class: "fas fa-pen", aria: { hidden: true }), i18n(:edit_information) ]),
                edit_admin_member_profile_path(person),
                class: "admin-btn-quiet"
      end

      def payment_history_action
        link_to safe_join([ helpers.tag.i(class: "fas fa-money-bill-wave", aria: { hidden: true }), i18n(:payment_history) ]),
                admin_payments_path(person_id: person.id),
                class: "admin-btn-quiet"
      end

      def make_donation_action
        return unless current_user.can?("sales.record")

        link_to safe_join([ helpers.tag.i(class: "fas fa-heart", aria: { hidden: true }), i18n(:make_donation) ]),
                helpers.admin_front_desk_path(person_id: person.id, donation: 1),
                class: "admin-btn-quiet"
      end

      def restore_user_form
        return unless current_user.can?("members.restore")

        form_tag restore_admin_member_path(person), method: :post, class: "flex items-center" do
          submit_tag(i18n(:restore_user),
                     class: GREEN_BUTTON)
        end
      end

      def delete_action
        # Same permission as Admin::MembersController#destroy, then the hierarchy for a record with an account.
        return unless current_user.can?("members.archive")
        return if user && !current_user.has_higher_permissions?(user)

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
                  class: "admin-btn-quiet-danger"
      end
    end
  end
end
