# frozen_string_literal: true

require "rails_helper"

RSpec.describe SuspendedPacksReturnJob do
  include ActiveSupport::Testing::TimeHelpers

  after { travel_back }

  let(:admin) { create(:user, :admin) }
  let(:person) { create(:person, :with_circus_membership) }
  let(:pack_formula) { create(:contribution_formula, :pack10) }
  let(:trimester_formula) { create(:contribution_formula, :trimester) }
  let!(:pack) { create(:contribution, person: person, contribution_formula: pack_formula, sessions_remaining: 7) }

  def upgrade_to(formula)
    result = People::ContributionUpgrader.new(person: person, from_contribution_id: pack.id, to_formula_id: formula.id,
                                              recorded_by_id: admin.id).call
    raise result.message unless result.success?

    result.new_contribution
  end

  it "gives the pack back with its sessions once the longer formula has ended" do
    trimester = upgrade_to(trimester_formula)

    travel_to(trimester.expires_at.end_of_day - 1.hour) { described_class.perform_now }
    expect(pack.reload).to be_suspended

    travel_to(trimester.expires_at + 1.day) do
      described_class.perform_now

      expect(pack.reload).to have_attributes(status: "active", sessions_remaining: 7, suspended_at: nil, suspended_reason: nil)
      expect(Attendances::CheckIn.new(person_id: person.id).call).to be_success
      expect(pack.reload.sessions_remaining).to eq(6)
    end
  end

  it "gives it back after the Circus membership has ended too, so that it is there at the next renewal" do
    trimester = upgrade_to(trimester_formula)
    person.memberships.sole.update!(ended_at: trimester.expires_at.to_date)

    travel_to(trimester.expires_at + 1.day) do
      described_class.perform_now

      expect(pack.reload).to be_active
      expect(pack.can_use?).to be(false)
    end
  end

  it "waits while another longer formula is running" do
    trimester = upgrade_to(trimester_formula)

    travel_to(trimester.expires_at + 1.day) do
      create(:contribution, person: person, contribution_formula: create(:contribution_formula, :annual))
      described_class.perform_now

      expect(pack.reload).to be_suspended
    end
  end

  it "does not depend on what other people have" do
    pack.suspend!(reason: "Test")
    create(:contribution, contribution_formula: trimester_formula)

    expect { described_class.perform_now }.to change { pack.reload.status }.from("suspended").to("active")
  end

  it "does not give back a pack whose own payment is cancelled" do
    payment = create(:payment, :cancel, person: person, recorded_by: admin)
    create(:payment_line, payment: payment, item_type: "Contribution", item_id: pack.id, person: person)
    pack.suspend!(reason: "Test")

    expect { described_class.perform_now }.not_to(change { pack.reload.status })
  end

  it "leaves other stopped contributions alone" do
    trimester = create(:contribution, person: person, contribution_formula: trimester_formula)
    trimester.suspend!(reason: "Test")
    pack.update!(status: :inactive)

    described_class.perform_now

    expect(trimester.reload).to be_suspended
    expect(pack.reload).to be_inactive
  end

  it "runs every night on staging and in production" do
    recurring = YAML.load_file(Rails.root.join("config/recurring.yml"))

    expect(recurring.values_at("staging", "production")).to all(include("suspended_packs_return" => include("class" => described_class.name)))
  end
end
