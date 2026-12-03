# frozen_string_literal: true

require "rails_helper"

RSpec.describe Backups::NightlySnapshotService do
  let(:commands) { [] }
  let(:rails_env) { "production" }
  let(:archive_credentials) do
    { endpoint: "https://s3.fr-par.scw.cloud", region: "fr-par", bucket: "circographe-originals",
      access_key_id: "SCWKEY", secret_access_key: "secret" }
  end

  before do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new(rails_env))
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:archive, rails_env.to_sym).and_return(archive_credentials)
    allow(Open3).to receive(:capture2e) do |env, *command|
      commands << [ env, command ]
      output = command[0..1] == %w[rclone lsf] && command.include?("--dirs-only") ? "2020-01-01/\n#{Date.current.iso8601}/\n" : ""
      [ output, instance_double(Process::Status, success?: true) ]
    end
  end

  it "syncs HD originals from the archive bucket to pCloud, keeping deletions aside" do
    expect(described_class.new.call).to be_success

    env, command = commands.find { |_env, cmd| cmd[0..1] == %w[rclone sync] }
    expect(command).to eq([ "rclone", "sync", "archive:circographe-originals", "pcloud-crypt:production/originals",
                            "--backup-dir", "pcloud-crypt:production/originals-deleted/#{Date.current.iso8601}" ])
    expect(env).to include("RCLONE_CONFIG_ARCHIVE_TYPE" => "s3",
                           "RCLONE_CONFIG_ARCHIVE_ENDPOINT" => "https://s3.fr-par.scw.cloud",
                           "RCLONE_CONFIG_ARCHIVE_SECRET_ACCESS_KEY" => "secret")
  end

  it "purges deleted originals older than the retention period only" do
    described_class.new.call

    purged = commands.filter_map { |_env, cmd| cmd.last if cmd[0..1] == %w[rclone purge] }
    expect(purged).to eq([ "pcloud-crypt:production/originals-deleted/2020-01-01" ])
  end

  context "when run by hand on staging" do
    let(:rails_env) { "staging" }

    it "backs up into the staging-test folder" do
      result = described_class.new.call

      expect(result.remote_path).to eq("pcloud-crypt:staging-test/#{Date.current.iso8601}.tar.gz")
      expect(commands.map(&:last)).to include(a_collection_including("rclone", "sync", "pcloud-crypt:staging-test/originals"))
    end

    it "reads the staging section of the shared credentials" do
      described_class.new.call

      env, = commands.find { |_env, cmd| cmd[0..1] == %w[rclone sync] }
      expect(Rails.application.credentials).to have_received(:dig).with(:archive, :staging).at_least(:once)
      expect(env).to include("RCLONE_CONFIG_ARCHIVE_ACCESS_KEY_ID" => "SCWKEY")
    end

    it "skips the originals sync while staging has no archive bucket" do
      allow(Rails.application.credentials).to receive(:dig).with(:archive, :staging).and_return(nil)

      expect(described_class.new.call).to be_success
      expect(commands.map(&:last)).not_to include(a_collection_including("sync"))
    end
  end

  it "refuses to run in other environments" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("development"))

    expect(described_class.new.call).not_to be_success
    expect(commands).to be_empty
  end

  it "reports a failure when the sync fails" do
    allow(Open3).to receive(:capture2e) do |_env, *command|
      [ "boom", instance_double(Process::Status, success?: command[0..1] != %w[rclone sync]) ]
    end

    result = described_class.new.call

    expect(result).not_to be_success
    expect(result.message).to include("rclone failed: boom")
  end
end
