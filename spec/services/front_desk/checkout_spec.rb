# frozen_string_literal: true

require "rails_helper"

RSpec.describe FrontDesk::Checkout do
  let(:volunteer) { create(:user, :volunteer, person: create(:person)) }
  let(:admin) { create(:user, :admin, person: create(:person)) }
  let(:basic) { create(:membership_type, :basic, price_cents: 100) }
  let(:circus) { create(:membership_type, :circus, price_cents: 1000) }
  let(:pack10) { create(:contribution_formula, :pack10, price_cents: 7000) }
  let(:person) { create(:person) }

  def checkout(items:, payer: person, recorded_by: volunteer, **attributes)
    described_class.new(recorded_by: recorded_by, payer_id: payer.id, items: items, **attributes).call
  end

  context "with a new person: Circus membership + Pack10 + check-in" do
    subject(:result) do
      checkout(items: [ { person_id: person.id, membership_type_id: circus.id, contribution_formula_id: pack10.id, check_in: "1" } ])
    end

    it "records one payment with one line per item" do
      expect { result }.to change(Payment, :count).by(1)

      expect(result.success?).to be(true)
      expect(result.payment).to have_attributes(person_id: person.id, total_cents: 8000, status: "success", recorded_by_id: volunteer.id)
      expect(result.payment.payment_lines.pluck(:item_type, :person_id, :amount_cents))
        .to contain_exactly([ "Membership", person.id, 1000 ], [ "Contribution", person.id, 7000 ])
    end

    it "creates the membership and the contribution, then checks the person in on the new pack" do
      expect(result.memberships.first).to have_attributes(membership_type_id: circus.id, started_at: Date.current)
      expect(result.attendances.size).to eq(1)
      expect(result.contributions.first.reload.sessions_remaining).to eq(9)
      expect(result.warnings).to be_empty
    end
  end

  it "records the visit of someone who buys a Basic membership" do
    result = checkout(items: [ { person_id: person.id, membership_type_id: basic.id, check_in: "1" } ])

    expect(result.warnings).to be_empty
    expect(result.attendances.sole).to have_attributes(person: person, contribution: nil)
  end

  it "records a donation once when the same form is sent twice" do
    uuid = SecureRandom.uuid
    results = nil

    expect { results = Array.new(2) { checkout(items: [], donation_cents: 500, request_uuid: uuid) } }.to change(Payment, :count).by(1)

    expect(results.map(&:success?)).to eq([ true, false ])
    expect(results.last.message).to eq(I18n.t("services.errors.payment_already_recorded"))
  end

  context "with a family paid by one parent" do
    let(:child) { create(:person) }

    it "puts the payment on the payer and each line on its beneficiary" do
      result = checkout(
        payer: person,
        items: [
          { person_id: person.id, membership_type_id: basic.id },
          { person_id: child.id, membership_type_id: circus.id, contribution_formula_id: pack10.id }
        ],
        donation_cents: 500
      )

      expect(result.success?).to be(true)
      expect(result.payment.person).to eq(person)
      expect(result.payment.total_cents).to eq(100 + 1000 + 7000 + 500)
      expect(result.payment.payment_lines.pluck(:item_type, :person_id))
        .to contain_exactly([ "Membership", person.id ], [ "Membership", child.id ], [ "Contribution", child.id ], [ "Donation", person.id ])
      expect(child.contributions.count).to eq(1)
    end
  end

  it "upgrades an ongoing Basic membership to Circus at full price" do
    current = create(:membership, :active, :current, person: person, membership_type: basic)

    result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id, contribution_formula_id: pack10.id } ])

    expect(result.success?).to be(true)
    expect(current.reload).to be_inactive
    expect(person.current_membership.membership_type).to eq(circus)
    expect(result.payment.total_cents).to eq(1000 + 7000)
  end

  it "renews a membership expiring within 30 days from the day after its end" do
    current = create(:membership, :active, person: person, membership_type: circus, started_at: 11.months.ago, ended_at: 10.days.from_now)

    result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id } ])

    expect(result.success?).to be(true)
    expect(result.memberships.first.started_at).to eq(current.ended_at + 1.day)
    expect(current.reload).to be_active
  end

  it "records a donation on its own" do
    result = checkout(items: [], donation_cents: 1500)

    expect(result.success?).to be(true)
    expect(result.payment.payment_lines.pluck(:item_type, :amount_cents)).to eq([ [ "Donation", 1500 ] ])
    expect(result.payment.payment_lines.first.description).to eq("Don")
  end

  describe "rollback" do
    it "sells nothing when a membership is already covered" do
      create(:membership, :active, :current, person: person, membership_type: circus)

      expect { checkout(items: [ { person_id: person.id, membership_type_id: circus.id } ]) }
        .not_to change(Payment, :count)
    end

    it "undoes the whole cart when one item fails" do
      child = create(:person)

      result = nil
      expect do
        result = checkout(items: [
          { person_id: person.id, membership_type_id: circus.id },
          { person_id: child.id, contribution_formula_id: pack10.id } # no Circus membership
        ])
      end.not_to change { [ Payment.count, Membership.count, Contribution.count ] }

      expect(result.success?).to be(false)
      expect(result.message).to be_present
    end

    it "refuses a contribution offered by a volunteer" do
      result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id, contribution_formula_id: pack10.id } ],
                        payment_method: "offered", offer_reason: "Bénévole")

      expect(result.success?).to be(false)
      expect(Membership.where(person: person)).to be_empty
    end
  end

  it "lets a volunteer offer a Circus membership, with a reason" do
    items = [ { person_id: person.id, membership_type_id: circus.id } ]

    expect(checkout(items: items, payment_method: "offered").success?).to be(false)
    expect(checkout(items: items, payment_method: "offered", offer_reason: "Bénévole").payment)
      .to have_attributes(total_cents: 0, offer_reason: "Bénévole")
  end

  it "lets a volunteer offer the upgrade to Circus" do
    create(:membership, :active, :current, person: person, membership_type: basic)

    result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id } ], payment_method: "offered", offer_reason: "Bénévole")

    expect(result.success?).to be(true)
    expect(person.reload.current_membership).to be_circus
  end

  it "lets an admin offer the whole cart" do
    result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id } ],
                      recorded_by: admin, payment_method: "offered", offer_reason: "Bénévole")

    expect(result.success?).to be(true)
    expect(result.payment).to have_attributes(payment_method: "offered", total_cents: 0)
  end

  describe "check-in after the sale" do
    it "keeps the sale and warns when the person is already checked in today" do
      create(:membership, :active, :current, person: person, membership_type: circus)
      create(:attendance, person: person, date: Date.current)

      result = checkout(items: [ { person_id: person.id, contribution_formula_id: pack10.id, check_in: true } ])

      expect(result.success?).to be(true)
      expect(result.attendances).to be_empty
      expect(result.warnings).to contain_exactly(a_string_including(person.full_name))
      expect(person.contributions.last.sessions_remaining).to eq(10)
    end

    it "warns instead of checking in a person without a usable contribution" do
      child = create(:person)
      create(:membership, :active, :current, person: child, membership_type: circus)

      result = checkout(items: [ { person_id: person.id, membership_type_id: basic.id }, { person_id: child.id, check_in: true } ])

      expect(result.success?).to be(true)
      expect(result.warnings).to contain_exactly(a_string_including(child.full_name))
      expect(child.attendances).to be_empty
    end
  end

  describe "check-in without a sale" do
    let(:member) { create(:person, :with_circus_membership) }

    it "uses a session and records no payment" do
      pack = create(:contribution, person: member, contribution_formula: pack10, sessions_remaining: 4)

      result = nil
      expect { result = checkout(payer_id: member.id, items: [ { person_id: member.id, check_in: true } ]) }.not_to change(Payment, :count)

      expect(result).to have_attributes(success?: true, payment: nil)
      expect(result.attendances.sole.contribution).to eq(pack)
      expect(pack.reload.sessions_remaining).to eq(3)
    end

    it "fails with the reason when nobody could be checked in" do
      result = checkout(payer_id: member.id, items: [ { person_id: member.id, check_in: true } ])

      expect(result.success?).to be(false)
      expect(result.message).to eq(I18n.t("services.front_desk_checkout.no_usable_contribution", name: member.full_name))
    end
  end

  describe "validation" do
    it "refuses an empty cart" do
      result = checkout(items: [ { person_id: person.id, check_in: false } ])

      expect(result.success?).to be(false)
      expect(result.message).to eq(I18n.t("services.front_desk_checkout.nothing_to_record"))
    end

    it "refuses the same person twice" do
      result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id }, { person_id: person.id, contribution_formula_id: pack10.id } ])

      expect(result.success?).to be(false)
      expect(result.message).to eq(I18n.t("services.front_desk_checkout.duplicate_person"))
    end
  end
end
