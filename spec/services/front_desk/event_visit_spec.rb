# frozen_string_literal: true

require "rails_helper"

RSpec.describe FrontDesk::EventVisit do
  let(:volunteer) { create(:user, :volunteer, person: create(:person)) }
  let(:event) { create(:event, name: "Marché de Noël", date: Time.current.change(hour: 12)) }
  let(:basic) { create(:membership_type, :basic, price_cents: 100) }
  let(:circus) { create(:membership_type, :circus, price_cents: 1000) }
  let(:person) { create(:person) }

  def checkout(items:, on: event, **attributes)
    FrontDesk::Checkout.new(recorded_by: volunteer, visit: described_class.new(on), payer_id: items.first[:person_id], items: items, **attributes).call
  end

  it "sells the simple membership and checks the person in on the event's list, not at training" do
    result = checkout(items: [ { person_id: person.id, membership_type_id: basic.id, check_in: "1" } ])

    expect(result.warnings).to be_empty
    expect(result.payment).to have_attributes(total_cents: 100, notes: start_with("Accueil Marché de Noël"))
    expect(result.memberships.sole).to have_attributes(started_at: Date.current, ended_at: Date.current + 1.year)
    expect(event.reload.attendance_list).to have_attributes(name: "Marché de Noël", list_type: "event")
    expect(event.attendance_list.attendances.sole).to have_attributes(person: person, contribution: nil)
    expect(Attendance.at_training).to be_empty
  end

  it "offers the membership with the event as the reason" do
    result = checkout(items: [ { person_id: person.id, membership_type_id: basic.id, check_in: "1" } ], payment_method: "offered")

    expect(result.payment).to have_attributes(total_cents: 0, offer_reason: "Marché de Noël")
  end

  it "only checks in a Circus member: no payment, no session used" do
    create(:membership, :active, :current, person: person, membership_type: circus)
    contribution = create(:contribution, :active, :with_sessions, person: person)

    expect { checkout(items: [ { person_id: person.id, check_in: "1" } ]) }
      .to not_change(Payment, :count).and not_change { contribution.reload.sessions_remaining }

    expect(event.reload.attendance_list.attendances.sole.person).to eq(person)
    expect(described_class.new(event).membership_options(person)).to be_empty
  end

  it "puts everyone on the same list, once each" do
    create(:membership, :active, :current, person: person, membership_type: basic)
    checkout(items: [ { person_id: person.id, check_in: "1" } ])
    again = checkout(items: [ { person_id: person.id, check_in: "1" } ], on: Event.find(event.id))
    other = create(:person)
    checkout(items: [ { person_id: other.id, membership_type_id: basic.id, check_in: "1" } ], on: Event.find(event.id))

    expect(again.success?).to be(false)
    expect(AttendanceList.sole.attendances.map(&:person)).to contain_exactly(person, other)
  end

  it "still allows the training of the same day" do
    create(:membership, :active, :current, person: person, membership_type: basic)
    checkout(items: [ { person_id: person.id, check_in: "1" } ])

    result = FrontDesk::Checkout.new(recorded_by: volunteer, payer_id: person.id, items: [ { person_id: person.id, check_in: "1" } ]).call

    expect(result.success?).to be(true)
  end

  it "refuses to check in someone without a membership" do
    result = checkout(items: [ { person_id: person.id, check_in: "1" } ])

    expect(result.success?).to be(false)
    expect(Attendance.count).to eq(0)
  end

  it "sells neither a Circus membership nor a contribution" do
    formula = create(:contribution_formula, :pack10)

    [ { membership_type_id: circus.id }, { contribution_formula_id: formula.id } ].each do |item|
      result = checkout(items: [ { person_id: person.id, **item } ])
      expect(result.message).to include(I18n.t("services.front_desk_checkout.not_sold_at_event"))
    end
    expect(described_class.new(event).membership_options(person).map(&:first)).to all(be_sold_at_events)
  end

  it "records a paper list afterwards on the day of the event" do
    past = create(:event, date: 3.days.ago)

    result = checkout(items: [ { person_id: person.id, membership_type_id: basic.id, check_in: "1" } ], on: past)

    expect(result.warnings).to be_empty
    expect(result.memberships.sole.started_at).to eq(3.days.ago.to_date)
    expect(result.attendances.sole.date).to eq(3.days.ago.to_date)
  end
end
