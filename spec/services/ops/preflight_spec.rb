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

  it "requires both destinations of the nightly snapshot" do
    allow(Open3).to receive(:capture2).with("rclone", "listremotes")
                                      .and_return([ "pcloud:\npcloud-crypt:\n", instance_double(Process::Status, success?: true) ])

    expect(result(:rclone_remote)).to have_attributes(ok?: false, blocking?: true, detail: "missing: gdrive-crypt")
  end

  it "requires a recent Umami dump, so statistics are kept from day one" do
    Dir.mktmpdir do |dir|
      dump = Pathname(dir).join("umami.sql.gz")
      allow(Backups::NightlySnapshotService).to receive(:umami_dump_path).and_return(dump)
      expect(result(:umami_dump)).to have_attributes(ok?: false, detail: "missing")

      File.write(dump, "dump")
      expect(result(:umami_dump)).to be_ok

      File.utime(2.days.ago.to_time, 2.days.ago.to_time, dump)
      expect(result(:umami_dump)).not_to be_ok
    end
  end

  it "only warns about maintenance mode, which is the last switch before opening" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("MAINTENANCE_MODE").and_return("true")

    expect(result(:maintenance_mode)).to have_attributes(ok?: false, blocking?: false)
  end

  it "lists blocking failures only" do
    expect(described_class.new.blocking_failures).to all(be_blocking)
  end

  it "reads the Litestream keys of its own environment" do
    keys = { replica_bucket: "b", replica_key_id: "k", replica_access_key: "s", replica_region: "fr-par", replica_endpoint: "https://e" }
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:litestream, Rails.env.to_sym, anything) { |*path| keys[path.last] }

    expect(result(:litestream_replica)).to be_ok
  end
end
