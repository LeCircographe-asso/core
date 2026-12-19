# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::MemberListStats do
  def count_for(stats, key)
    stats[:memberships_by_category].to_h { |category, count| [ category.key, count ] }[key]
  end

  describe "#call" do
    it "counts active memberships by category, matching MembershipType#category (not #name)" do
      create(:membership, :active, membership_type: create(:membership_type, :basic))
      create(:membership, :active, membership_type: create(:membership_type, :circus))
      create(:membership, :active, membership_type: create(:membership_type, :circus))
      create(:membership, :expired, started_at: 2.days.ago, membership_type: create(:membership_type, :circus))

      stats = described_class.new.call

      expect(count_for(stats, "basic")).to eq(1)
      expect(count_for(stats, "circus")).to eq(2)
    end

    it "ignores memberships whose end date is past even if still stored as active" do
      create(:membership, :active, membership_type: create(:membership_type, :circus))
      create(:membership, :active, started_at: 2.years.ago, ended_at: 1.year.ago,
                                   membership_type: create(:membership_type, :circus))

      stats = described_class.new.call

      expect(count_for(stats, "circus")).to eq(1)
      expect(stats[:active_memberships]).to eq(1)
    end
  end
end
