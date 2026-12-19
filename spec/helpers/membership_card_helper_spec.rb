# frozen_string_literal: true

require "rails_helper"

RSpec.describe MembershipCardHelper, type: :helper do
  describe "#membership_card_display_name" do
    it "uses full name when present" do
      user = build(:user)
      allow(user).to receive(:full_name).and_return("Ada Lovelace")
      expect(helper.membership_card_display_name(user)).to eq("Ada Lovelace")
    end

    it "falls back to member id" do
      user = build(:user, id: 42)
      allow(user).to receive(:full_name).and_return("")
      expect(helper.membership_card_display_name(user)).to eq("Membre 42")
    end
  end
end
