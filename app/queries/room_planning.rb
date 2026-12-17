# frozen_string_literal: true

# Une semaine de la salle, jour par jour : réservations (refusées et annulées exclues), événements
# et ouverture au public, dans l'ordre des heures. Page admin « Planning » des réservations.
class RoomPlanning
  # kind : :booking, :event ou :opening_hours ; record : RoomBooking, Event ou nil.
  Entry = Data.define(:kind, :record, :slot) do
    # Sans heures connues (demande en cours) ou jour plein d'un événement sur plusieurs jours.
    def whole_day? = slot.from.zero? && slot.to == 24 * 60
  end

  attr_reader :week_start

  # statuses : réservations à montrer (toutes celles qui ne sont ni refusées ni annulées par défaut).
  def self.week_of(date, statuses: nil) = new(date.beginning_of_week(:monday), statuses:)

  def initialize(week_start, statuses: nil)
    @week_start = week_start
    @statuses = statuses
  end

  def dates = (week_start..week_end).to_a
  def week_end = week_start + 6

  # { date => [Entry, ...] } pour les 7 jours, vides compris.
  def days
    @days ||= begin
      by_date = (bookings + events + opening_hours).group_by { |entry| entry.slot.date }
      dates.index_with { |date| by_date.fetch(date, []).sort_by { |entry| [ entry.slot.from, entry.slot.to ] } }
    end
  end

  private

  def bookings
    scope = @statuses ? RoomBooking.where(status: @statuses) : RoomBooking.where.not(status: RoomBooking::CLOSED_STATUSES)
    scope.where(starts_on: ..week_end, ends_on: week_start..).includes(:days).order(:starts_on, :id).flat_map do |booking|
      in_week(booking.slots).map { |slot| Entry.new(kind: :booking, record: booking, slot:) }
    end
  end

  def events
    RoomOccupancy.events_between(week_start, week_end).flat_map do |event|
      in_week(RoomOccupancy.event_slots(event)).map { |slot| Entry.new(kind: :event, record: event, slot:) }
    end
  end

  def opening_hours
    RoomOccupancy.opening_slots(dates).map { |slot| Entry.new(kind: :opening_hours, record: nil, slot:) }
  end

  def in_week(slots) = slots.select { |slot| slot.date.between?(week_start, week_end) }
end
