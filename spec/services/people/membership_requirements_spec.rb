# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::MembershipRequirements do
  include ActiveSupport::Testing::TimeHelpers

  let(:basic) { create(:membership_type, :basic) }
  let(:circus) { create(:membership_type, :circus) }
  let(:no_contact) { { emergency_contact_name: nil, emergency_contact_phone: nil } }
  let(:child) { create(:person, birth_date: 9.years.ago, **no_contact) }
  let(:seller) { create(:user, :admin) }

  def sell(person, type)
    People::MembershipSale.for(person: person, membership_type: type, payment_method: "cash", recorded_by_id: seller.id).call
  end

  it "sells a Basic membership without a birth date, and asks for it when moving to Circus" do
    person = create(:person, birth_date: nil)
    expect(described_class.new(person).fields_to_ask([ basic ])).to be_empty
    expect(sell(person, basic)).to be_success

    expect(described_class.new(person).fields_to_ask([ basic, circus ])).to include(:birth_date)
    expect(sell(person, circus).message).to eq(I18n.t("services.errors.membership_needs_birth_date", name: person.full_name, type: circus.name))
    expect(person.reload.current_membership.membership_type).to eq(basic)
  end

  it "refuses a first Circus membership without a birth date" do
    person = create(:person, birth_date: nil)

    expect(sell(person, circus)).not_to be_success
    expect(person.memberships).to be_empty
  end

  it "sells a Basic membership to a minor without emergency contact" do
    expect(sell(child, basic)).to be_success
  end

  it "refuses a Circus membership to the same minor, bought new or as an upgrade" do
    message = I18n.t("services.errors.membership_needs_emergency_contact", name: child.full_name, type: circus.name)

    expect(sell(child, circus).message).to eq(message)
    sell(child, basic)
    expect(sell(child, circus).message).to eq(message)
    expect(child.reload.current_membership.membership_type).to eq(basic)
  end

  it "asks no contact from someone who turned 18 since the record was saved" do
    adult = travel_to(1.year.ago) { create(:person, birth_date: 17.years.ago, **no_contact) }

    expect(adult.is_minor).to be true
    expect(described_class.new(adult).fields_to_ask([ circus ])).to be_empty
    expect(sell(adult, circus)).to be_success
  end

  describe ".complete" do
    it "fills what is missing and never replaces what is known" do
      child.emergency_contact_name = "Paul Parent"

      described_class.complete(child, { "emergency_contact_name" => "Someone Else", "emergency_contact_phone" => "0612345670", "last_name" => "Hacked" })

      expect(child).to have_attributes(emergency_contact_name: "Paul Parent", emergency_contact_phone: "0612345670")
      expect(child.last_name).not_to eq("Hacked")
    end
  end
end
