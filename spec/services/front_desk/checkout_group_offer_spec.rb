# frozen_string_literal: true

require "rails_helper"

# Several memberships paid at the price of a group offer.
RSpec.describe FrontDesk::Checkout, "with a group offer" do
  let(:volunteer) { create(:user, :volunteer, person: create(:person)) }
  let!(:circus) { create(:membership_type, :circus, name: "Adhésion Cirque", price_cents: 1000) }
  let!(:basic) { create(:membership_type, :basic, price_cents: 100) }
  let(:offer) { create(:group_offer, name: "Famille", people_count: 3, price_cents: 2500) }
  let(:family) { create_list(:person, 3) }

  def checkout(people: family, types: {}, **attributes)
    items = people.map { |person| { person_id: person.id, membership_type_id: types.fetch(person, circus).id } }
    described_class.new(recorded_by: volunteer, payer_id: people.first.id, items: items, group_offer_id: offer.id, **attributes).call
  end

  it "records one payment at the offer price, and one membership each" do
    result = checkout

    expect(result).to be_success
    expect(result.payment).to have_attributes(total_cents: 2500, group_offer: offer)
    expect(result.payment.payment_lines.order(:id).pluck(:person_id, :amount_cents, :description))
      .to eq(family.zip([ 834, 833, 833 ]).map { |person, cents| [ person.id, cents, "Adhésion Cirque (forfait Famille)" ] })
    expect(family.map { |person| person.reload.current_membership.membership_type }).to all(eq(circus))
  end

  it "leaves the rest of the visit at its own price" do
    visitor = create(:person)
    formula = create(:contribution_formula, :day, price_cents: 400, membership_type: circus)
    items = [ *family, visitor ].map { |person| { person_id: person.id, membership_type_id: (person == visitor ? basic : circus).id } }
    items.first[:contribution_formula_id] = formula.id

    result = described_class.new(recorded_by: volunteer, payer_id: visitor.id, items: items, group_offer_id: offer.id, donation_cents: 500).call

    expect(result.payment.total_cents).to eq(2500 + 100 + 400 + 500)
    expect(result.payment.payment_lines.find_by(person: visitor, item_type: "Membership").amount_cents).to eq(100)
  end

  it "counts an upgrade like any other membership of the group" do
    create(:membership, :active, :current, person: family.last, membership_type: basic)

    result = checkout

    expect(result.payment.total_cents).to eq(2500)
    expect(result.payment.payment_lines.find_by(person: family.last)).to have_attributes(amount_cents: 833, description: /\APassage d'adhésion.*\(forfait Famille\)\z/)
  end

  it "sells nothing when the number of people is not the right one" do
    expect do
      result = checkout(people: family.first(2))
      expect(result.message).to eq("Le forfait « Famille » demande 3 adhésions Cirque dans ce passage : il y en a 2.")
    end.not_to change(Membership, :count)
    expect(checkout(people: [ *family, create(:person) ])).not_to be_success
  end

  it "refuses an offer archived since the page was opened" do
    offer.archive!

    expect(checkout.message).to include("n'est plus en vente")
  end

  it "refuses an offer that no longer saves money, its price raised while the page was open" do
    offer.create_price_change!(3000)

    expect { expect(checkout.message).to eq("Le forfait « Famille » ne fait plus payer moins : rechargez la page.") }.not_to change(Payment, :count)
  end

  it "ignores the offer when the memberships are given for free" do
    result = checkout(payment_method: "offered", offer_reason: "Bénévoles")

    expect(result.payment).to have_attributes(total_cents: 0, group_offer: nil)
  end

  it "is proposed at an event only for memberships sold there" do
    event = create(:event)
    visitors = create(:group_offer, membership_category: basic.membership_category, price_cents: 300)

    expect(FrontDesk::TrainingVisit.new.group_offers).to contain_exactly(offer, visitors)
    expect(FrontDesk::EventVisit.new(event).group_offers).to eq([ visitors ])
  end
end
