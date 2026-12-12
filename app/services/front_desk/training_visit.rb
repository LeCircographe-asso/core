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

    # [[type, ce que l'achat représente]] : règle unique Person#membership_purchase_kind.
    def membership_options(person)
      MembershipType.available_for(person).order(:category, :price_cents).filter_map do |membership_type|
        kind = person.membership_purchase_kind(membership_type)
        [ membership_type, kind ] if kind
      end
    end

    def sells_membership?(_membership_type) = true

    def present?(person)
      person.attendances.at_training.exists?(date: date)
    end

    # [présence, nil] ou [nil, raison].
    def check_in(person)
      visitor = person.basic_visitor?
      contribution = person.contributions.usable.detect(&:can_use?) unless visitor
      return [ nil, I18n.t("services.front_desk_checkout.no_usable_contribution", name: person.full_name) ] unless contribution || visitor

      result = AttendanceManagement::CheckInService.new(person_id: person.id, contribution_id: contribution&.id).call
      return [ result.attendance, nil ] if result.success?

      [ nil, I18n.t("services.front_desk_checkout.check_in_failed", name: person.full_name, message: result.message) ]
    end
  end
end
