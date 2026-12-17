# frozen_string_literal: true

require "rails_helper"

RSpec.describe FeatureFlag do
  it "follows the server default until the switch is flipped, then the latest change" do
    allow(Rails.application.config.x).to receive(:public_registration_enabled).and_return(false)
    expect(described_class.enabled?(:public_registration)).to be(false)

    described_class.switch!(:public_registration, enabled: true, by: nil)
    expect(described_class.enabled?(:public_registration)).to be(true)

    described_class.switch!(:public_registration, enabled: false, by: nil)
    expect(described_class.enabled?(:public_registration)).to be(false)
    expect(FeatureFlagChange.count).to eq(2)
  end

  it "keeps switches independent" do
    described_class.switch!(:room_booking, enabled: true, by: nil)

    expect(described_class.enabled?(:bug_report_widget)).to be(false)
  end

  it "raises on an unknown switch instead of answering" do
    expect { described_class.enabled?(:room_bookin) }.to raise_error(ArgumentError)
  end

  it "never edits nor deletes a logged change" do
    described_class.switch!(:room_booking, enabled: true, by: nil)
    change = FeatureFlagChange.last

    expect { change.update!(enabled: false) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { change.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "writes each switch to the super admin journal" do
    admin = create(:user, :super_admin)

    described_class.switch!(:room_booking, enabled: true, by: admin)

    expect(JournalEntry.last).to have_attributes(event: "feature_flag.switched", actor: admin, data: { "flag" => "room_booking", "enabled" => true })
  end
end
