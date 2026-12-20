# frozen_string_literal: true

module FrontDesk
  # Passage à un événement (docs/domain/happy_path_flows.md §8) : un adhérent en cours est seulement
  # pointé, sans paiement ni séance décomptée ; les autres prennent l'adhésion simple. Tout le monde va
  # dans le registre de l'événement, à sa date : on peut saisir la feuille papier les jours suivants.
  class EventVisit < TrainingVisit
    attr_reader :event

    def initialize(event)
      super()
      @event = event
    end

    def date = event.attendance_date

    def label = "Accueil #{event.name}"

    def default_offer_reason = event.name

    def contributions? = false

    def contribution_options(_person) = []

    def lendable_contributions(_person) = Contribution.none

    def membership_options(person)
      return [] if person.current_membership || person.member_on?(date)

      MembershipType.sold_at_events.available_for(person).includes(:membership_category, :rate).order(:price_cents).map { |membership_type| [ membership_type, :new ] }
    end

    def group_offers = super.joins(:membership_category).where(membership_categories: { sold_at_events: true })

    def sells_membership?(membership_type)
      MembershipType.sold_at_events.exists?(membership_type.id)
    end

    def present?(person)
      event.attendance_list&.attendances&.exists?(person_id: person.id, date: date) || false
    end

    def check_in(person, **)
      result = Attendances::Creator.new(person_id: person.id, attendance_list_id: event.attendance_list!.id, date: date).call
      result.success? ? [ result.attendance, nil ] : [ nil, result.message ]
    end
  end
end
