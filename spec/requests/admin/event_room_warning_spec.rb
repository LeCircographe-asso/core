# frozen_string_literal: true

require "rails_helper"

# Decision of 2026-12-22: planning an event while the room is booked warns, and never refuses.
RSpec.describe "Event planned while the room is booked", :room_booking_enabled, type: :request do
  let(:day) { Date.current + 11 }
  let(:warning) { I18n.t("room_bookings.conflicts.event_side", names: "Cie du Vent (#{I18n.t('room_bookings.statuses.confirmed')})") }

  before do
    login_as(create(:user, :admin))
    create(:room_booking, status: :confirmed, daily_start_time: "10:00", daily_end_time: "18:00")
  end

  it "saves the event and says who holds the room, then repeats it on the form" do
    post admin_events_path, params: { event: { name: "Scène ouverte", date: day.in_time_zone.change(hour: 14) } }

    event = Event.find_by!(name: "Scène ouverte")
    expect(flash[:notice]).to include(warning)

    get edit_admin_event_path(event)
    expect(CGI.unescapeHTML(response.body)).to include(warning)
  end

  it "says nothing when the event is outside the booked hours" do
    post admin_events_path, params: { event: { name: "Soirée", date: day.in_time_zone.change(hour: 20) } }

    expect(Event.find_by!(name: "Soirée")).to be_present
    expect(flash[:notice]).to eq(I18n.t("admin.events.create.created"))
  end
end
