# frozen_string_literal: true

require "rails_helper"

RSpec.describe Versionable do
  shared_examples "a catalogue whose price change is all or nothing" do
    it "keeps the sold version on sale when the new price is refused" do
      expect { sold.create_price_change!(0) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(sold.class.current_versions.where(name: sold.name)).to contain_exactly(sold)
      expect(PriceChangeLog.where(loggable: sold)).to be_empty
    end
  end

  describe MembershipType do
    let(:sold) { create(:membership_type, category: :circus).tap { |type| create(:membership, membership_type: type) } }

    it_behaves_like "a catalogue whose price change is all or nothing"
  end

  describe ContributionFormula do
    let(:sold) do
      create(:contribution_formula, membership_type: create(:membership_type, category: :circus)).tap do |formula|
        create(:contribution, contribution_formula: formula)
      end
    end

    it_behaves_like "a catalogue whose price change is all or nothing"
  end
end
