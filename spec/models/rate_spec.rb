# frozen_string_literal: true

require "rails_helper"

RSpec.describe Rate do
  it "finds the rates the code knows, creating them once in an empty database" do
    expect(described_class.for_key("reduced")).to have_attributes(requires_reason?: true, legacy_kind: "reduced")
    expect { described_class.for_key("reduced") }.not_to change(described_class, :count)
    expect(described_class.for_key("unknown")).to be_nil
  end

  describe "a rate added by an admin" do
    let(:family) { described_class.create!(name: "Famille", rank: 5) }
    let(:solidarity) { described_class.create!(name: "Solidaire", requires_reason: true, rank: 20) }
    let(:person) { create(:person) }

    it "is sold to everyone, or only to people with a reason" do
      open_price = create(:membership_type, :circus, rate_kind: nil, rate: family)
      reserved_price = create(:membership_type, :circus, rate_kind: nil, rate: solidarity)

      expect([ open_price.rate_kind, reserved_price.rate_kind ]).to eq(%w[standard reduced])
      expect(MembershipType.available_for(person)).to include(open_price)
      expect(MembershipType.available_for(person)).not_to include(reserved_price)

      person.update!(reduced_rate_eligible: true, reduced_rate_reason: "Étudiant")
      expect(MembershipType.available_for(person)).to include(open_price, reserved_price)
    end

    it "is not deleted while a price uses it" do
      create(:contribution_formula, rate_kind: nil, rate: family)

      expect(family.destroy).to be false
    end
  end
end
