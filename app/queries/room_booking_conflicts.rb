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

  def events
    RoomOccupancy.events_between(@slots.first.date, @slots.last.date)
                 .filter_map { |event| conflict(:event, event, RoomOccupancy.event_slots(event)) }
  end

  def opening_hours
    [ conflict(:opening_hours, nil, RoomOccupancy.opening_slots(@slots.map(&:date))) ].compact
  end

  def conflict(kind, record, other_slots)
    by_date = other_slots.group_by(&:date)
    dates = @slots.select { |slot| by_date.fetch(slot.date, []).any? { |other| slot.overlaps?(other) } }.map(&:date).uniq
    Conflict.new(kind: kind, record: record, dates: dates) if dates.any?
  end
end
