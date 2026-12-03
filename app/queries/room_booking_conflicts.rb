# frozen_string_literal: true

# Ce qui occupe déjà la salle pendant une réservation : autres réservations (option ou confirmée),
# événements, et horaires d'ouverture au public. Chaque conflit liste les jours concernés.
class RoomBookingConflicts
  Conflict = Data.define(:kind, :record, :dates)

  def initialize(booking)
    @booking = booking
    @slots = booking.slots
  end

  def all
    @all ||= @slots.empty? ? [] : bookings + events + opening_hours
  end

  # Seules les réservations bloquent : un événement ou l'ouverture au public ne fait qu'avertir.
  def blocking
    @blocking ||= @slots.empty? ? [] : bookings
  end

  private

  def bookings
    @bookings ||= RoomBooking.holding.where.not(id: @booking.id).includes(:days)
                             .where(starts_on: ..@slots.last.date, ends_on: @slots.first.date..)
                             .order(:starts_on).filter_map { |other| conflict(:booking, other, other.slots) }
  end

  # Un événement sans heure de fin est supposé durer jusqu'à la fin de sa journée.
  def events
    first = @slots.first.date.beginning_of_day
    last = @slots.last.date.end_of_day
    Event.where(date: ..last)
         .where("COALESCE(events.ends_at, events.date) >= ?", first)
         .order(:date).filter_map { |event| conflict(:event, event, event_slots(event)) }
  end

  def event_slots(event)
    finish = event.ends_at || event.date.end_of_day
    (event.date.to_date..finish.to_date).map do |date|
      TimeSlot.new(date: date,
                   from: date == event.date.to_date ? TimeSlot.minutes(event.date) : 0,
                   to: date == finish.to_date ? TimeSlot.minutes(finish) : 24 * 60)
    end
  end

  def opening_hours
    closure = ExceptionalClosure.first
    ranges = weekly_ranges
    slots = @slots.filter_map do |slot|
      range = ranges[(slot.date.wday - 1) % 7]
      TimeSlot.for(slot.date, *range) if range && !closed_on?(closure, slot.date)
    end
    [ conflict(:opening_hours, nil, slots) ].compact
  end

  # Index 0 = lundi, comme OpeningHour::DAYS ; nil = fermé.
  def weekly_ranges
    OpeningHour.schedule_hash.values_at(*OpeningHour::DAYS.keys.map(&:to_s)).map do |value|
      OpeningHour.parse_range!(value) unless value == "Fermé"
    end
  end

  def closed_on?(closure, date)
    closure&.active? && date >= Date.current && (closure.ends_on.nil? || date <= closure.ends_on)
  end

  def conflict(kind, record, other_slots)
    by_date = other_slots.group_by(&:date)
    dates = @slots.select { |slot| by_date.fetch(slot.date, []).any? { |other| slot.overlaps?(other) } }.map(&:date).uniq
    Conflict.new(kind: kind, record: record, dates: dates) if dates.any?
  end
end
