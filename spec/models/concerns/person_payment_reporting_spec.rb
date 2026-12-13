# frozen_string_literal: true

require "rails_helper"

RSpec.describe PersonPaymentReporting do
  let(:payer) { create(:person, :with_circus_membership) }
  let(:beneficiary) { create(:person, :with_circus_membership) }
  let(:admin_user) { create(:user, :admin) }
  let(:formula) { create(:contribution_formula, :day) }

  # One payment by `payer`, one contribution for each of them.
  def sell(**payment)
    items = [ payer, beneficiary ].map { |person| { person_id: person.id, contribution_formula_id: formula.id } }
    FrontDesk::Checkout.new(recorded_by: admin_user, payer_id: payer.id, items: items, **payment).call
  end

  describe "#contribution_purchases_count" do
    it "counts only the contributions that actually belong to the person, not every line of a shared payment" do
      sell(payment_method: "cash")

      expect(payer.contribution_purchases_count).to eq(1)
      expect(beneficiary.contribution_purchases_count).to eq(1)
    end
  end

  describe "offered payments reporting" do
    it "attributes offered counts/totals to the beneficiary, not just the payer" do
      sell(payment_method: "offered", offer_reason: "Solidarity")

      expect(beneficiary.offered_payments_count).to eq(1)
      expect(beneficiary.offered_payments_total).to eq(0)
      expect(beneficiary.free_offers_count).to eq(1)
      expect(beneficiary.paid_offers_count).to eq(0)
    end

    it "does not attribute another beneficiary's line amount to the payer's total" do
      payment = create(:payment, :success, person: payer, payment_method: :offered, offer_reason: "Solidarity", total_cents: 1000)
      [ payer, beneficiary ].each do |owner|
        create(:payment_line, payment: payment, person: owner, item_type: "Contribution", amount_cents: 500,
                              item_id: create(:contribution, person: owner).id)
      end

      # Le paiement total est 1000 (2 x 500), mais chaque bénéficiaire ne "possède" que sa ligne.
      expect(payer.offered_payments_total).to eq(500)
      expect(beneficiary.offered_payments_total).to eq(500)
    end
  end
end
