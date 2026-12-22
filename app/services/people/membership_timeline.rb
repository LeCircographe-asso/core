# frozen_string_literal: true

module People
  # Parcours d'adhésion reconstitué d'une personne (lot 1, historique) : première adhésion, renouvellements,
  # passage Basique → Cirque, interruptions et numéros, dans l'ordre. Lecture seule, affiché dans l'admin.
  class MembershipTimeline
    Event = Data.define(:date, :kind, :details)
    KIND_ORDER = %i[lapsed expired joined renewed upgraded number].freeze

    def initialize(person)
      @person = person
    end

    def events
      (membership_events + number_events).sort_by { |event| [ event.date, KIND_ORDER.index(event.kind) ] }
    end

    private

    attr_reader :person

    def membership_events
      events = []
      covered_until = nil
      previous = nil

      person.memberships.includes(membership_type: :membership_category).order(:started_at).each do |membership|
        start = membership.started_at.to_date
        if covered_until && start > covered_until + 1
          events << Event.new(date: covered_until, kind: :lapsed, details: { until: start })
        end
        events << Event.new(date: start, kind: kind_for(previous, membership),
                            details: { type: membership.membership_type.name, ended_at: membership.ended_at&.to_date })
        covered_until = [ covered_until, membership.ended_at&.to_date ].compact.max
        previous = membership
      end

      events << Event.new(date: covered_until, kind: :expired, details: {}) if covered_until && covered_until < Date.current
      events
    end

    def kind_for(previous, membership)
      return :joined unless previous
      return :upgraded if membership.membership_type.outranks?(previous.membership_type)

      :renewed
    end

    def number_events
      person.member_number_histories.map do |history|
        Event.new(date: history.assigned_at.to_date, kind: :number, details: { number: history.member_number })
      end
    end
  end
end
