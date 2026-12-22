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

  describe "offered sale with a donation" do
    let(:items) { [ { person_id: person.id, membership_type_id: circus.id } ] }

    def offered_with_donation(**attributes)
      checkout(items: items, payment_method: "offered", offer_reason: "Bénévole", donation_cents: 500, **attributes)
    end

    it "records the donation as its own payment, counted as money received" do
      result = nil
      expect { result = offered_with_donation(donation_payment_method: "card") }.to change(Payment, :count).by(2)

      offered, donation = result.payments
      expect(result.success?).to be(true)
      expect(offered).to have_attributes(payment_method: "offered", total_cents: 0, offer_reason: "Bénévole")
      expect(offered.payment_lines.pluck(:item_type)).to eq([ "Membership" ])
      expect(donation).to have_attributes(payment_method: "card", total_cents: 500, offer_reason: nil)
      expect(donation.payment_lines.pluck(:item_type, :amount_cents)).to eq([ [ "Donation", 500 ] ])
      expect(Payment.received).to contain_exactly(donation)
    end

    it "lets a volunteer who may only offer memberships add a donation" do
      expect(offered_with_donation.success?).to be(true)
      expect(person.reload.current_membership).to be_opens_training
    end

    it "refuses an offered donation" do
      result = nil
      expect { result = offered_with_donation(donation_payment_method: "offered") }.not_to change(Payment, :count)

      expect(result.success?).to be(false)
    end

    it "records a donation alone in cash when the method is offered" do
      result = checkout(items: [], payment_method: "offered", donation_cents: 500)

      expect(result.payments.sole).to have_attributes(payment_method: "cash", total_cents: 500)
    end

    it "records each payment once when the same form is sent twice" do
      uuid = SecureRandom.uuid
      offered_with_donation(request_uuid: uuid)

      expect { offered_with_donation(request_uuid: uuid) }.not_to change(Payment, :count)
    end
  end

  it "lets a volunteer offer the upgrade to Circus" do
    create(:membership, :active, :current, person: person, membership_type: basic)

    result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id } ], payment_method: "offered", offer_reason: "Bénévole")

    expect(result.success?).to be(true)
    expect(person.reload.current_membership).to be_opens_training
  end

  context "with a reduced rate" do
    let(:reduced) { create(:membership_type, :circus, name: "Cirque réduit", rate_kind: "reduced", price_cents: 700) }

    def sell(**declaration)
      checkout(items: [ { person_id: person.id, membership_type_id: reduced.id, **declaration } ])
    end

    it "asks for a reason, and for details when it is « Autre »" do
      [ {}, { reduced_rate_reason: "Autre" } ].each do |declaration|
        expect(sell(**declaration).message).to eq(I18n.t("services.errors.reduced_rate_needs_reason", name: person.full_name))
      end
      expect(person.reload).not_to be_reduced_rate_eligible
    end

    it "declares the reduced rate on the record while selling" do
      expect(sell(reduced_rate_reason: "RSA").payment.total_cents).to eq(700)
      expect(person.reload).to have_attributes(reduced_rate_eligible: true, reduced_rate_reason: "RSA")
    end

    it "keeps the reason already recorded" do
      person.update!(reduced_rate_eligible: true, reduced_rate_reason: "Étudiant")

      expect(sell(reduced_rate_reason: "RSA").success?).to be(true)
      expect(person.reload.reduced_rate_reason).to eq("Étudiant")
    end

    it "needs no reason from a minor, even when the birth date is given during the sale" do
      person.update!(birth_date: nil)

      result = sell(birth_date: 9.years.ago.to_date.iso8601, emergency_contact_name: "Lou Fil", emergency_contact_phone: "0612345678")

      expect(result.success?).to be(true)
      expect(person.reload.reduced_rate_reason).to eq("Mineur")
    end
  end

  context "with a formula change" do
    let(:annual) { create(:contribution_formula, :annual, price_cents: 12_000) }
    let!(:pack) { create(:contribution, :active, :with_sessions, person: person, contribution_formula: pack10) }

    before { create(:membership, :active, :current, person: person, membership_type: circus) }

    it "replaces the pack at full price, and checks in on the new contribution" do
      sessions = pack.sessions_remaining
      result = checkout(items: [ { person_id: person.id, contribution_formula_id: annual.id, check_in: "1" } ])

      expect(result.payment.total_cents).to eq(12_000)
      expect(pack.reload).to have_attributes(status: "suspended", sessions_remaining: sessions)
      expect(result.attendances.sole.contribution).to eq(result.contributions.sole)
    end

    it "refuses to buy the formula already running" do
      result = checkout(items: [ { person_id: person.id, contribution_formula_id: pack10.id } ])

      expect(result.message).to eq(I18n.t("services.front_desk_checkout.contribution_already_covered", name: person.full_name))
      expect(Payment.count).to eq(0)
    end

    it "undoes the change when another item is refused" do
      result = checkout(items: [ { person_id: person.id, contribution_formula_id: annual.id },
                                 { person_id: create(:person).id, contribution_formula_id: annual.id } ])

      expect(result.success?).to be(false)
      expect(pack.reload).to be_active
    end
  end

  context "with a lent pack" do
    let(:lender) { create(:person) }
    let!(:pack) { create(:contribution, :active, :with_sessions, person: lender, contribution_formula: pack10) }

    it "checks in a Circus member on someone else's pack, without payment" do
      create(:membership, :active, :current, person: person, membership_type: circus)

      expect { checkout(items: [ { person_id: person.id, check_in: "1", lent_contribution_id: pack.id } ]) }
        .to change { pack.reload.sessions_remaining }.by(-1).and not_change(Payment, :count)
      expect(Attendance.sole).to have_attributes(person: person, contribution: pack)
    end

    it "keeps the membership sold and warns when the pack cannot be lent" do
      pack.suspend!(reason: "Test")
      result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id, check_in: "1", lent_contribution_id: pack.id } ])

      expect(result.payment).to be_present
      expect(result.attendances).to be_empty
      expect(result.warnings.size).to eq(1)
    end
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

    it "refuses a membership type that is no longer on sale" do
      circus.archive!

      expect { @result = checkout(items: [ { person_id: person.id, membership_type_id: circus.id } ]) }.not_to change(Payment, :count)
      expect(@result.success?).to be(false)
      expect(@result.message).to eq(I18n.t("services.front_desk_checkout.no_longer_sold", name: circus.name))
    end

    it "refuses a contribution formula that is no longer on sale" do
      create(:membership, person: person, membership_type: circus)
      pack10.archive!

      expect { @result = checkout(items: [ { person_id: person.id, contribution_formula_id: pack10.id } ]) }.not_to change(Contribution, :count)
      expect(@result.success?).to be(false)
      expect(@result.message).to eq(I18n.t("services.front_desk_checkout.no_longer_sold", name: pack10.name))
    end
  end
end
