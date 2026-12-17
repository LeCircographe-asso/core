# frozen_string_literal: true

require "rails_helper"

RSpec.describe Backups::NightlySnapshotJob do
  def stub_result(success:, message: "")
    result = Backups::NightlySnapshotService::Result.new(success?: success, remote_paths: [], errors: [], message: message)
    allow(Backups::NightlySnapshotService).to receive(:new).and_return(instance_double(Backups::NightlySnapshotService, call: result))
  end

  it "fails loudly so the missed backup reaches the bug reports screen" do
    stub_result(success: false, message: "pcloud-crypt:production: rclone failed")

    expect { described_class.perform_now }.to raise_error(described_class::SnapshotFailed, /rclone failed/)
  end

  it "completes quietly when the snapshot succeeded" do
    stub_result(success: true)

    expect { described_class.perform_now }.not_to raise_error
  end
end
