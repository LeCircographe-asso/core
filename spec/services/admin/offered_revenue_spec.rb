# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Offered payments and revenue" do
  it "counts only the money received, everywhere a total is shown" do
    create(:payment, :success, total_cents: 1_000)
    create(:payment, :success, total_cents: 12_000, payment_method: :offered, offer_reason: "Solidarité")
    create(:payment, :pending, total_cents: 700)

    expect(Admin::DashboardStatsBuilder.call[:revenue_month_cents]).to eq(1000)
    expect(Payment.total_successful_amount).to eq(1_000)
    expect(PaymentQuery.total_amount).to eq(1_000)
  end
end
