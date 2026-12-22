# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::PaymentPeriod do
  let(:today) { Date.new(2026, 12, 15) }

  def period(params) = described_class.from(params, today: today)

  it "moves to the neighbour period, never past the current one" do
    quarter = period(period: "quarter", start_date: "2026-08-10")

    expect(quarter.range).to eq(Date.new(2026, 7, 1)..Date.new(2026, 9, 30))
    expect(quarter.shift_params(-1)).to eq(period: "quarter", start_date: "2026-04-01")
    expect(quarter.shift_params(1)).to eq(period: "quarter", start_date: "2026-10-01")
    expect(period(period: "month").shift_params(1)).to be_nil
    expect(period(period: "all").shift_params(-1)).to be_nil
  end

  it "starts a new kind of period from today when the shown one contains it" do
    expect(period(period: "custom", start_date: "2026-10-01", end_date: "2026-12-15").reference_date).to eq(today)
    expect(period(period: "month", start_date: "2026-02-01").reference_date).to eq(Date.new(2026, 2, 1))
    expect(period(period: "custom", end_date: "2025-06-30").reference_date).to eq(Date.new(2025, 6, 30))
    expect(period(period: "custom", start_date: "2026-11-01").reference_date).to eq(today)
  end

  it "swaps free dates given in the wrong order" do
    expect(period(start_date: "2026-12-01", end_date: "2026-11-01").range).to eq(Date.new(2026, 11, 1)..Date.new(2026, 12, 1))
  end
end
