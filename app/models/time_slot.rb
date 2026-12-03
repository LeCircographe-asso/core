# frozen_string_literal: true

# Créneau d'un seul jour, en minutes depuis minuit. Sans heures connues, il occupe la journée entière.
TimeSlot = Data.define(:date, :from, :to) do
  def self.for(date, start_time, end_time)
    return new(date: date, from: 0, to: 24 * 60) unless start_time && end_time

    new(date: date, from: minutes(start_time), to: minutes(end_time))
  end

  def self.minutes(time)
    (time.hour * 60) + time.min
  end

  # Deux créneaux qui se suivent (12h–14h puis 14h–16h) ne se chevauchent pas.
  def overlaps?(other)
    date == other.date && from < other.to && other.from < to
  end
end
