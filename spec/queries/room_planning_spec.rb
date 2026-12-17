# frozen_string_literal: true

require "rails_helper"

# Default hours: closed on Monday, 14:00 - 22:00 the other days.
RSpec.describe RoomPlanning do
  let(:monday) { Date.current.next_week }
  let(:planning) { described_class.week_of(monday + 3) }

  def entries_on(date) = planning.days.fetch(date).map { |entry| [ entry.kind, entry.slot.from / 60, entry.slot.to / 60 ] }

  it "covers Monday to Sunday of the given day's week" do
    expect(planning.days.keys).to eq((monday..monday + 6).to_a)
  end

  it "lists bookings, events and opening hours of each day, by start time" do
    create(:room_booking, status: :confirmed, starts_on: monday + 1, ends_on: monday + 1,
                          daily_start_time: "09:00", daily_end_time: "12:00")
    create(:event, date: (monday + 1).in_time_zone.change(hour: 20), ends_at: (monday + 1).in_time_zone.change(hour: 23))

    expect(entries_on(monday + 1)).to eq([ [ :booking, 9, 12 ], [ :opening_hours, 14, 22 ], [ :event, 20, 23 ] ])
    expect(entries_on(monday)).to eq([])
  end

  it "keeps open requests, without hours as the whole day, and leaves out declined and cancelled ones" do
    create(:room_booking, project_name: "Demande", starts_on: monday, ends_on: monday)
    create(:room_booking, status: :declined, starts_on: monday, ends_on: monday)
    create(:room_booking, status: :cancelled, starts_on: monday, ends_on: monday)

    entry = planning.days.fetch(monday).sole
    expect(entry.record.project_name).to eq("Demande")
    expect(entry).to be_whole_day
  end

  it "shows only the given statuses when asked, as for a volunteer" do
    create(:room_booking, project_name: "Demande", starts_on: monday, ends_on: monday)
    create(:room_booking, project_name: "En option", status: :option, starts_on: monday, ends_on: monday,
                          daily_start_time: "09:00", daily_end_time: "10:00")
    create(:room_booking, project_name: "Confirmée", status: :confirmed, starts_on: monday, ends_on: monday,
                          daily_start_time: "10:00", daily_end_time: "12:00")

    confirmed_only = described_class.week_of(monday, statuses: %w[confirmed])
    expect(confirmed_only.days.fetch(monday).map { |entry| entry.record.project_name }).to eq([ "Confirmée" ])
  end

  it "does not show an event ending at midnight on the next day" do
    create(:event, date: (monday + 1).in_time_zone.change(hour: 20), ends_at: (monday + 2).in_time_zone)

    expect(entries_on(monday + 1)).to include([ :event, 20, 24 ])
    expect(entries_on(monday + 2).map(&:first)).not_to include(:event)
  end

  it "keeps only the days of the week for a longer booking" do
    create(:room_booking, status: :option, starts_on: monday - 3, ends_on: monday + 1,
                          daily_start_time: "09:00", daily_end_time: "12:00")

    expect(planning.days.values.flatten.count { |entry| entry.kind == :booking }).to eq(2)
  end
end
