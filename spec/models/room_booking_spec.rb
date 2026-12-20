# frozen_string_literal: true

require "rails_helper"

RSpec.describe RoomBooking, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  it "accepts a request without hours until the slot is held" do
    booking = build(:room_booking)
    expect(booking).to be_valid

    %w[option confirmed].each do |status|
      booking.status = status
      expect(booking).not_to be_valid
    end

    booking.assign_attributes(daily_start_time: "10:00", daily_end_time: "18:00")
    expect(booking).to be_valid
  end

  it "refuses an end before the start, for days and for hours" do
    booking = build(:room_booking, ends_on: Date.current + 9, daily_start_time: "18:00", daily_end_time: "10:00")

    expect(booking).not_to be_valid
    expect(booking.errors).to include(:ends_on, :daily_end_time)
  end

  it "accepts a single day" do
    expect(build(:room_booking, ends_on: Date.current + 10)).to be_valid
  end

  it "refuses past dates from the public only" do
    booking = build(:room_booking, starts_on: Date.yesterday)

    expect(booking).to be_valid
    expect(booking.valid?(:public_request)).to be(false)
  end

  it "refuses an unknown status instead of raising" do
    expect(build(:room_booking, status: "maybe")).not_to be_valid
  end

  it "keeps typed hours unchanged, in winter and in summer" do
    [ Date.new(2027, 1, 11), Date.new(2027, 7, 12) ].each do |date|
      travel_to(date.in_time_zone.change(hour: 9)) do
        booking = create(:room_booking, starts_on: date, ends_on: date + 1, daily_start_time: "14:00", daily_end_time: "18:00")
        booking.days.create!(date: date + 1, start_time: "08:30", end_time: "10:00")

        saved = described_class.find(booking.id)
        expect(saved.daily_start_time.strftime("%H:%M")).to eq("14:00")
        expect(saved.slots.map { |slot| [ slot.date, slot.from, slot.to ] })
          .to eq([ [ date, 14 * 60, 18 * 60 ], [ date + 1, (8 * 60) + 30, 10 * 60 ] ])
      end
    end
  end

  it "refuses a period longer than a year" do
    expect(build(:room_booking, ends_on: 2.years.from_now.to_date)).not_to be_valid
  end

  describe "special days" do
    let(:booking) { build(:room_booking, daily_start_time: "10:00", daily_end_time: "18:00") }
    let(:first_day) { booking.starts_on }

    it "replaces the hours of one day and skips an unused day" do
      booking.days.build(date: first_day, start_time: "14:00", end_time: "16:00")
      booking.days.build(date: first_day + 1, unused: true)

      expect(booking).to be_valid
      expect(booking.slots.map { |slot| [ slot.date, slot.from / 60, slot.to / 60 ] })
        .to eq([ [ first_day, 14, 16 ], [ first_day + 2, 10, 18 ] ])
    end

    it "refuses a day outside the period, twice the same day, or no day left" do
      [ [ { date: first_day - 1, unused: true } ],
        [ { date: first_day, unused: true }, { date: first_day, unused: true } ],
        Array.new(3) { |offset| { date: first_day + offset, unused: true } } ].each do |days|
        booking.days.reset
        booking.days.build(days)

        expect(booking).not_to be_valid
        expect(booking.errors).to include(:days)
      end
    end

    it "needs hours on a used day" do
      booking.days.build(date: first_day)

      expect(booking).not_to be_valid
    end
  end

  describe "holding a taken slot" do
    let(:hours) { { daily_start_time: "10:00", daily_end_time: "18:00" } }
    let(:booking) { create(:room_booking, **hours) }

    before { create(:room_booking, project_name: "Autre", status: :option, **hours) }

    it "is refused unless the admin allows the overlap" do
      %w[option confirmed].each { |status| expect(booking.update(status: status)).to be(false) }

      expect(booking.update(status: "confirmed", allow_overlap: true)).to be(true)
    end

    it "is not asked again while the slot stays the same, but is when it changes" do
      booking.update!(status: "confirmed", allow_overlap: true)
      saved = described_class.find(booking.id)

      expect(saved.update(internal_notes: "Clé donnée")).to be(true)
      expect(saved.update(daily_end_time: "17:00")).to be(false)
    end

    it "lets a request be discussed or declined" do
      %w[in_discussion declined].each { |status| expect(booking.update(status: status)).to be(true) }
    end
  end

  describe "#review" do
    let(:admin) { create(:user, :admin) }
    let(:message) { ContactMessage.create!(name: "Ada", email: "ada@example.com", category: "creative_hosting", body: "Bonjour") }
    let(:booking) { create(:room_booking, contact_message: message) }

    it "marks the linked message handled once the request leaves received" do
      expect(booking.review({ internal_notes: "Rappeler" }, by: admin)).to be(true)
      expect(message.reload).to be_pending

      expect(booking.review({ status: "in_discussion" }, by: admin)).to be(true)
      expect(message.reload).to have_attributes(status: "handled", handled_by_user: admin)
      expect(booking.reload.updated_by_user).to eq(admin)
    end

    it "marks the message handled when the team creates the request from it" do
      created = build(:room_booking, contact_message: message)

      expect(created.review({ status: "received" }, by: admin)).to be(true)
      expect(message.reload).to be_handled
    end

    it "changes nothing when invalid" do
      expect(booking.review({ status: "confirmed" }, by: admin)).to be(false)

      expect(booking.reload).to be_received
      expect(message.reload).to be_pending
    end
  end

  it "survives the deletion of its contact message" do
    message = ContactMessage.create!(name: "Ada", email: "ada@example.com", category: "creative_hosting", body: "Bonjour")
    booking = create(:room_booking, contact_message: message)

    message.destroy!

    expect(booking.reload.contact_message).to be_nil
  end
end
