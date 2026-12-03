# frozen_string_literal: true

require "rails_helper"

RSpec.describe RoomBookingConflicts do
  # Lundi à mercredi, hors horaires d'ouverture par défaut (14:00 - 22:00, fermé le lundi).
  let(:monday) { Date.current.next_week }
  let(:booking) do
    build(:room_booking, starts_on: monday, ends_on: monday + 2, daily_start_time: "09:00", daily_end_time: "12:00")
  end

  def held(**attrs)
    create(:room_booking, project_name: "Autre", starts_on: monday, ends_on: monday, daily_start_time: "09:00",
                          daily_end_time: "12:00", status: :confirmed, **attrs)
  end

  def found
    booking.conflicts.all.map { |conflict| [ conflict.kind, conflict.dates ] }
  end

  it "finds nothing on a free slot" do
    expect(found).to eq([])
  end

  it "reports a held booking only for the overlapping days" do
    held(starts_on: monday + 2, ends_on: monday + 5)

    expect(found).to eq([ [ :booking, [ monday + 2 ] ] ])
  end

  it "ignores bookings that follow each other, other days and requests not held yet" do
    held(daily_start_time: "12:00", daily_end_time: "14:00")
    held(starts_on: monday + 3, ends_on: monday + 4)
    held(status: :in_discussion)
    held(status: :cancelled)

    expect(found).to eq([])
  end

  it "ignores itself" do
    booking.update!(status: :confirmed)

    expect(found).to eq([])
  end

  it "treats a request without hours as the whole day" do
    booking.assign_attributes(daily_start_time: nil, daily_end_time: nil, ends_on: monday)
    held(daily_start_time: "20:00", daily_end_time: "22:00")

    expect(found).to eq([ [ :booking, [ monday ] ] ])
  end

  it "uses the special days of both bookings" do
    other = held(ends_on: monday + 2)
    other.days.create!(date: monday, unused: true)
    other.days.create!(date: monday + 1, start_time: "18:00", end_time: "20:00")
    booking.days.build(date: monday + 2, start_time: "07:00", end_time: "08:00")

    expect(found).to eq([])
  end

  it "reports events, draft included, up to the end of the day without an end time" do
    create(:event, status: :draft, date: (monday + 1).in_time_zone.change(hour: 8), ends_at: nil)
    create(:event, date: monday.in_time_zone.change(hour: 18), ends_at: monday.in_time_zone.change(hour: 23))

    expect(found).to eq([ [ :event, [ monday + 1 ] ] ])
  end

  it "reports an event that started the day before" do
    create(:event, date: (monday - 1).in_time_zone.change(hour: 20), ends_at: monday.in_time_zone.change(hour: 10))

    expect(found).to eq([ [ :event, [ monday ] ] ])
  end

  it "reports public opening hours, closed days aside" do
    booking.daily_end_time = "15:00"

    expect(found).to eq([ [ :opening_hours, [ monday + 1, monday + 2 ] ] ])
  end

  it "does not report opening hours during an exceptional closure" do
    booking.daily_end_time = "15:00"
    ExceptionalClosure.current.update!(active: true, ends_on: monday + 1)

    expect(found).to eq([ [ :opening_hours, [ monday + 2 ] ] ])
  end

  it "blocks on bookings only" do
    booking.daily_end_time = "15:00"
    other = held

    expect(booking.conflicts.blocking.map(&:record)).to eq([ other ])
  end

  it "answers nothing for an unusable period" do
    booking.ends_on = monday - 1

    expect(found).to eq([])
  end
end
