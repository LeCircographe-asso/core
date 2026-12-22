# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Payments::PaymentSummaryComponent, type: :component do
  let(:payments_relation) { Payment.all }

  it "shows the received total once, with donations as a part of it (not added on top)" do
    render_inline(described_class.new(payments: payments_relation, total_amount: 10_000, total_donation: 3_000))

    expect(page).to have_text("100,00 €")
    expect(page).to have_text("30,00 €")
    expect(page).to have_no_text("130,00 €")
    expect(page).to have_no_text("Revenus totaux")
  end

  it "mentions the offered amount only when there is one" do
    render_inline(described_class.new(payments: payments_relation, total_amount: 10_000, total_offered: 1_500))

    expect(page).to have_text("15,00 €")
  end
end
