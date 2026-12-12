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

      def kind_label(kind)
        return t("#{I18N_SCOPE}.kinds.renewal", date: l(person.membership_renewal_date)) if kind == :renewal

        t("#{I18N_SCOPE}.kinds.#{kind}")
      end

      # Même règle que People::ContributionCreator : une cotisation active et utilisable
      # bloque tout nouvel achat (le passage de formule se fait sur la fiche membre).
      def contribution_blocked?
        person.contributions.active.usable.exists?
      end

      def contribution_formulas
        @contribution_formulas ||= ContributionFormula.offered_to(person).to_a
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

        @usable_contribution = person.contributions.usable.includes(:contribution_formula).detect(&:can_use?)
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
