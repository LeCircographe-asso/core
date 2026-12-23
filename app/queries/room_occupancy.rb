# frozen_string_literal: true

# Créneaux où la salle sert déjà à autre chose qu'une réservation : événements et ouverture au public.
# Partagé par la détection de conflits (RoomBookingConflicts) et le planning (RoomPlanning).
module RoomOccupancy
  module_function

  # Événements qui touchent ces jours (first..last, des Date).
  def events_between(first, last)
    Event.where(date: ..last.end_of_day)
         .where("COALESCE(events.ends_at, events.date) >= ?", first.beginning_of_day)
         .order(:date)
  end

  # Un événement sans heure de fin est supposé durer jusqu'à la fin de sa journée. S'il finit à
  # minuit pile un autre jour, ce jour-là n'est pas occupé : pas de créneau 00:00 – 00:00.
  def event_slots(event)
    finish = event.ends_at || event.date.end_of_day
    last_day = finish.to_date
    last_day -= 1 if finish > event.date && finish == finish.beginning_of_day
    (event.date.to_date..last_day).map do |date|
      TimeSlot.new(date: date,
                   from: date == event.date.to_date ? TimeSlot.minutes(event.date) : 0,
                   to: date == finish.to_date ? TimeSlot.minutes(finish) : 24 * 60)
    end
  end

  # The other way round (decision of 2026-12-22): the room requests, option or confirmed, that hold
  # the room while this event runs. A warning for whoever plans the event, never a refusal.
  def bookings_during(event)
    return [] unless event.date

    by_date = event_slots(event).group_by(&:date)
    RoomBooking.holding.includes(:days).where(starts_on: ..by_date.keys.max, ends_on: by_date.keys.min..).order(:starts_on)
               .select { |booking| booking.slots.any? { |slot| by_date.fetch(slot.date, []).any? { |other| slot.overlaps?(other) } } }
  end

  # Ouverture au public d'après les horaires actuels, sauf fermeture exceptionnelle à venir.
  def opening_slots(dates)
    closure = ExceptionalClosure.first
    ranges = weekly_ranges
    dates.filter_map do |date|
      range = ranges[(date.wday - 1) % 7]
      TimeSlot.for(date, *range) if range && !closed_on?(closure, date)
    end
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
end
