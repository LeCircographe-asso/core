# frozen_string_literal: true

require "rails_helper"

RSpec.describe GroupOffer do
  it "shares its price to the cent" do
    expect(build(:group_offer, price_cents: 2500, people_count: 3).shares).to eq([ 834, 833, 833 ])
    expect(build(:group_offer, price_cents: 4000, people_count: 4).shares).to eq([ 1000 ] * 4)
  end

  it "needs at least two people and 1 € for each" do
    expect(build(:group_offer, people_count: 1)).not_to be_valid
    expect(build(:group_offer, people_count: 4, price_cents: 400)).to be_valid

    too_cheap = build(:group_offer, people_count: 4, price_cents: 399)
    expect(too_cheap).not_to be_valid
    expect(too_cheap.errors.full_messages).to eq([ "Le prix doit faire au moins 1 € par personne, soit 4 €" ])
  end

  it "opens a new version once sold, and cannot be deleted" do
    offer = create(:group_offer)
    create(:payment, group_offer: offer)

    expect(offer.create_price_change!(3000)).to have_attributes(version: 2, price_cents: 3000, people_count: 3)
    expect(offer.reload).to have_attributes(price_cents: 2500, current_version?: false)
    expect(offer.destroy).to be(false)
  end
end
