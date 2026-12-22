# frozen_string_literal: true

require "rails_helper"

RSpec.describe Backups::NightlySnapshotJob do
  def stub_result(success:, message: "")
    result = Backups::NightlySnapshotService::Result.new(success?: success, remote_paths: [], errors: [ message ].compact_blank, message: message)
    allow(Backups::NightlySnapshotService).to receive(:new).and_return(instance_double(Backups::NightlySnapshotService, call: result))
  end

  it "fails loudly so the missed backup reaches the bug reports screen" do
    stub_result(success: false, message: "pcloud-crypt:production: rclone failed")

    expect { described_class.perform_now }.to raise_error(described_class::SnapshotFailed, /rclone failed/)
  end

  it "emails the super admins about the failure" do
    stub_result(success: false, message: "Umami dump missing")

    expect { described_class.perform_now }.to raise_error(described_class::SnapshotFailed)
      .and have_enqueued_mail(BackupMailer, :snapshot_failed).with([ "Umami dump missing" ])
  end

  it "still fails loudly when the alert email cannot be queued" do
    stub_result(success: false, message: "boom")
    allow(BackupMailer).to receive(:snapshot_failed).and_raise(StandardError, "smtp down")

    expect { described_class.perform_now }.to raise_error(described_class::SnapshotFailed, "boom")
  end

  it "completes quietly, without email, when the snapshot succeeded" do
    stub_result(success: true)

    expect { described_class.perform_now }.not_to have_enqueued_mail(BackupMailer, :snapshot_failed)
  end
end
