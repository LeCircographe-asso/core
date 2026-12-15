# frozen_string_literal: true

module Admin
  module FrontDesk
    # Une personne du panier d'accueil : son état réel et ce qu'on peut lui vendre
    # ici (règles : le contexte du passage, FrontDesk::TrainingVisit ou EventVisit).
    class CartRowComponent < ViewComponent::Base
      I18N_SCOPE = "admin.front_desk.cart_row"

      def initialize(person:, visit: ::FrontDesk::TrainingVisit.new)
        @person = person
        @visit = visit
      end

      private

      attr_reader :person, :visit

      def row_id
        "front_desk_cart_row_#{person.id}"
      end

      def field_name(attribute)
        "checkout[items][#{person.id}][#{attribute}]"
      end

      def membership_options
        @membership_options ||= visit.membership_options(person)
      end

      # À un événement, qui n'est pas adhérent vient pour adhérer : le premier type est déjà choisi.
      def preselected?(membership_type = membership_options.dig(0, 0))
        visit.event.present? && membership_type.present? && membership_type == membership_options.dig(0, 0)
      end

      # Même phrase dite pour l'entraînement du jour ou pour l'événement.
      def visit_text(key)
        t("#{I18N_SCOPE}.#{"event." if visit.event}#{key}")
      end

      # Événement passé : l'adhésion en cours a commencé après, elle ne couvrait pas ce jour-là.
      def membership_after_visit?
        visit.event.present? && !person.member_on?(visit.date)
      end

      def kind_label(kind)
        return t("#{I18N_SCOPE}.kinds.renewal", date: l(person.membership_renewal_date)) if kind == :renewal

        t("#{I18N_SCOPE}.kinds.#{kind}")
      end

      def contribution_options
        @contribution_options ||= visit.contribution_options(person)
      end

      def contribution_kind_label(kind)
        t("#{I18N_SCOPE}.contribution_kinds.upgrade") if kind == :upgrade
      end

      # Le tarif réduit reste à déclarer : le motif apparaît quand on choisit un tarif réduit.
      def reduced_rate_to_declare?
        !person.reduced_rate_eligible? && (membership_options + contribution_options).any? { |item, _kind| item.reduced_rate? }
      end

      # Prêt de carnet : seulement pour qui n'a pas de cotisation à soi.
      def lendable_contributions
        @lendable_contributions ||= usable_contribution || present_today? ? [] : visit.lendable_contributions(person).to_a
      end

      def lendable_options
        lendable_contributions.map do |contribution|
          [ t("#{I18N_SCOPE}.loan_option", name: contribution.person.full_name, count: contribution.sessions_remaining), contribution.id ]
        end
      end

      def current_membership
        @current_membership ||= person.current_membership
      end

      def membership_summary
        return t("#{I18N_SCOPE}.no_membership") unless current_membership

        t("#{I18N_SCOPE}.membership_until", name: current_membership.membership_type.name, date: l(current_membership.ended_at))
      end

      def circus_now?
        person.can_buy_contribution_formulas?
      end

      def usable_contribution
        return @usable_contribution if defined?(@usable_contribution)

        @usable_contribution = person.usable_contributions.detect(&:can_use?)
      end

      def usable_contribution_summary
        name = usable_contribution.contribution_formula.name
        return name unless usable_contribution.has_session_limit?

        t("#{I18N_SCOPE}.sessions_left", name: name, count: usable_contribution.sessions_remaining)
      end

      def present_today?
        visit.present?(person)
      end

      def price(cents)
        helpers.number_to_currency(cents / 100.0, unit: "€", separator: ",", delimiter: " ", format: "%n\u00a0%u")
      end
    end
  end
end
