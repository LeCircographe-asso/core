# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::MembershipTimeline do
  let(:person) { create(:person, :without_membership) }
  let(:basic) { create(:membership_type, :basic) }
  let(:circus) { create(:membership_type, :circus) }

  it "rebuilds joining, upgrade, gap, renewal and numbers in order" do
    create(:membership, person: person, membership_type: basic, started_at: Date.new(2023, 1, 10), ended_at: Date.new(2024, 1, 10), status: :expired)
    create(:membership, person: person, membership_type: circus, started_at: Date.new(2023, 6, 1), ended_at: Date.new(2024, 6, 1), status: :expired)
    create(:membership, person: person, membership_type: circus, started_at: Date.new(2025, 3, 1), ended_at: Date.new(2026, 3, 1), status: :expired)
    create(:member_number_history, person: person, member_number: "25C001", assigned_at: Date.new(2025, 3, 1))

    events = described_class.new(person).events

    expect(events.map(&:kind)).to eq(%i[joined upgraded lapsed renewed number expired])
    expect(events.find { |event| event.kind == :lapsed }.details).to eq(until: Date.new(2025, 3, 1))
  end

  it "is empty for someone who never joined" do
    expect(described_class.new(person).events).to be_empty
  end
end
