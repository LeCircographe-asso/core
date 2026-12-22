# frozen_string_literal: true

require "rails_helper"

RSpec.describe Dateable do
  include ActiveSupport::Testing::TimeHelpers

  let(:person) { create(:person) }
  let(:admin) { create(:user, :admin) }

  def payment_at(time)
    create(:payment, :success, person: person, recorded_by: admin, created_at: time)
  end

  it "keeps the whole last day of the period for datetime columns" do
    travel_to Time.zone.parse("2026-12-02 10:00") do # a Wednesday
      late_sunday = payment_at(Time.zone.parse("2026-12-06 22:30"))
      late_month_end = payment_at(Time.zone.parse("2026-12-31 23:00"))
      next_week = payment_at(Time.zone.parse("2026-12-07 00:30"))

      expect(Payment.this_week).to include(late_sunday)
      expect(Payment.this_week).not_to include(next_week)
      expect(Payment.this_month).to include(late_month_end)
    end
  end

  it "uses the model's date column when it has one" do
    today = create(:attendance, person: person, date: Date.current)
    yesterday = create(:attendance, person: create(:person), date: Date.yesterday)

    expect(Attendance.today).to contain_exactly(today)
    expect(Attendance.today).not_to include(yesterday)
  end
end
