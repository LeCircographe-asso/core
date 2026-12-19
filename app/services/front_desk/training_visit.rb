# frozen_string_literal: true

module FrontDesk
  # Contexte d'un passage : ce qu'on peut vendre, à quelle date, et dans quel registre on pointe.
  # Ici l'accueil habituel (entraînement du jour). Voir FrontDesk::EventVisit pour un événement.
  # Les mêmes méthodes servent à l'écran (CartRowComponent) et à l'enregistrement (Checkout).
  class TrainingVisit
    def event = nil

    def date = Date.current

    def label = "Accueil"

    def default_offer_reason = nil

    def contributions? = true

    # [[type, ce que l'achat représente]] : règle unique Person#membership_purchase_kind. Les deux tarifs
    # sont proposés : le réduit se déclare en vendant (Person#declare_reduced_rate!).
    def membership_options(person)
      MembershipType.current_versions.includes(:membership_category, :rate).order(:category, :price_cents).filter_map do |membership_type|
        kind = person.membership_purchase_kind(membership_type)
        [ membership_type, kind ] if kind
      end
    end

    # [[formule, ce que l'achat représente]] : règle unique Person#contribution_purchase_kind.
    def contribution_options(person)
      ContributionFormula.for_circus_members.current_versions.by_terms.filter_map do |formula|
        kind = person.contribution_purchase_kind(formula)
        [ formula, kind ] if kind
      end
    end

    # Carnets d'autres personnes, à utiliser quand `person` n'a pas de cotisation à elle.
    def lendable_contributions(person)
      Contribution.lendable.where.not(person_id: person.id).joins(:person).merge(Person.active)
                  .includes(:person).order("people.last_name", "people.first_name")
    end

    # Forfaits de groupe proposés ici. L'écran ne montre que ceux qui vont au panier (front_desk_cart_controller.js).
    def group_offers = GroupOffer.current_versions

    def sells_membership?(_membership_type) = true

    def present?(person)
      person.attendances.at_training.exists?(date: date)
    end

    # Rien à vendre ni à choisir : on peut pointer cette personne d'un seul appui.
    def ready_to_check_in?(person)
      !present?(person) && (person.basic_visitor? || own_contribution(person).present?)
    end

    # La cotisation de la personne qui servira aujourd'hui (aucune pour une visite en Basique).
    def own_contribution(person)
      person.usable_contributions.detect(&:can_use?) unless person.basic_visitor?
    end

    # [présence, nil] ou [nil, raison]. `lent_contribution` : le carnet de quelqu'un d'autre, choisi à l'accueil.
    def check_in(person, lent_contribution: nil)
      visitor = person.basic_visitor?
      contribution = lent_contribution || own_contribution(person) unless visitor
      return [ nil, I18n.t("services.front_desk_checkout.no_usable_contribution", name: person.full_name) ] unless contribution || visitor

      result = Attendances::CheckIn.new(person_id: person.id, contribution_id: contribution&.id).call
      return [ result.attendance, nil ] if result.success?

      [ nil, I18n.t("services.front_desk_checkout.check_in_failed", name: person.full_name, message: result.message) ]
    end
  end
end
