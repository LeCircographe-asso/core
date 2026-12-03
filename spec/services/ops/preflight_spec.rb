# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ops::Preflight do
  def result(key)
    described_class.new.call.find { |check| check.key == key }
  end

  it "reports every check with a translated label" do
    checks = described_class.new.call

    expect(checks.map(&:key)).to eq(described_class::CHECKS)
    checks.each { |check| expect(I18n.t("ops.preflight.#{check.key}", raise: true)).to be_present }
  end

  it "fails, blocking, when the master key cannot decrypt the credentials" do
    allow(Rails.application.credentials).to receive(:config).and_raise(ActiveSupport::MessageEncryptor::InvalidMessage)

    expect(result(:credentials_readable)).to have_attributes(ok?: false, blocking?: true)
  end

  it "checks the contact inbox and the reference data" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CONTACT_EMAIL_GENERAL").and_return("contact@lecircographe.fr")
    create(:membership_type, category: :circus, effective_until: nil)
    create(:contribution_formula)

    expect(result(:contact_inbox)).to be_ok
    expect(result(:reference_data)).to be_ok
  end

  it "does not count archived formulas as reference data" do
    create(:membership_type, category: :circus, effective_until: nil)
    create(:contribution_formula, effective_until: 1.day.ago)

    expect(result(:reference_data)).not_to be_ok
  end

  it "requires the nightly snapshot entry to name the job and a schedule" do
    allow(Rails.application).to receive(:config_for).and_call_original
    allow(Rails.application).to receive(:config_for).with(:recurring).and_return({ nightly_snapshot: { class: "Backups::NightlySnapshotJob" } })

    expect(result(:nightly_snapshot_schedule)).not_to be_ok
  end

  it "only warns about maintenance mode, which is the last switch before opening" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("MAINTENANCE_MODE").and_return("true")

    expect(result(:maintenance_mode)).to have_attributes(ok?: false, blocking?: false)
  end

  it "lists blocking failures only" do
    expect(described_class.new.blocking_failures).to all(be_blocking)
  end
end
