# frozen_string_literal: true

require "rails_helper"

RSpec.describe Backups::NightlySnapshotService do
  let(:commands) { [] }
  let(:rails_env) { "production" }
  let(:today) { Date.current.iso8601 }
  let(:archive_credentials) do
    { endpoint: "https://s3.fr-par.scw.cloud", region: "fr-par", bucket: "circographe-originals",
      access_key_id: "SCWKEY", secret_access_key: "secret" }
  end
  let(:dump_dir) { Pathname(Dir.mktmpdir("umami-dump")) }
  let(:umami_dump) { dump_dir.join("umami.sql.gz").tap { File.write(it, "dump") } }
  # Command → [output, success?]; anything else succeeds with no output.
  let(:command_results) { {} }
  let(:down_remote) { nil }

  def ran?(*prefix)
    commands.any? { |_env, cmd| cmd.first(prefix.size) == prefix }
  end

  before do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new(rails_env))
    allow(described_class).to receive(:umami_dump_path).and_return(umami_dump)
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:archive, rails_env.to_sym).and_return(archive_credentials)
    allow(Open3).to receive(:capture2e) do |env, *command|
      commands << [ env, command ]
      if down_remote && command[0..1] == %w[rclone copyto] && command.last.start_with?(down_remote)
        next [ "#{down_remote} unreachable", instance_double(Process::Status, success?: false) ]
      end
      output, ok = command_results.find { |prefix, _| command.first(prefix.size) == prefix }&.last
      output ||= "ok\n" if command.last == "PRAGMA integrity_check;"
      output ||= "2020-01-01/\n#{today}/\n" if command[0..1] == %w[rclone lsf] && command.include?("--dirs-only")
      [ output.to_s, instance_double(Process::Status, success?: ok != false) ]
    end
  end

  after { FileUtils.rm_rf(dump_dir) }

  it "uploads the same archive to pCloud and to the association's Drive" do
    result = described_class.new.call

    expect(result).to be_success
    expect(result.remote_paths).to eq([ "pcloud-crypt:production/#{today}.tar.gz", "gdrive-crypt:production/#{today}.tar.gz" ])
  end

  it "syncs HD originals from the archive bucket to each destination, keeping deletions aside" do
    described_class.new.call

    syncs = commands.select { |_env, cmd| cmd[0..1] == %w[rclone sync] }
    expect(syncs.map(&:last)).to eq(%w[pcloud-crypt gdrive-crypt].map do |remote|
      [ "rclone", "sync", "archive:circographe-originals", "#{remote}:production/originals",
        "--backup-dir", "#{remote}:production/originals-deleted/#{today}" ]
    end)
    expect(syncs.first.first).to include("RCLONE_CONFIG_ARCHIVE_TYPE" => "s3",
                                         "RCLONE_CONFIG_ARCHIVE_ENDPOINT" => "https://s3.fr-par.scw.cloud",
                                         "RCLONE_CONFIG_ARCHIVE_SECRET_ACCESS_KEY" => "secret")
  end

  it "purges deleted originals older than the retention period only" do
    described_class.new.call

    purged = commands.filter_map { |_env, cmd| cmd.last if cmd[0..1] == %w[rclone purge] }
    expect(purged).to eq(%w[pcloud-crypt gdrive-crypt].map { "#{it}:production/originals-deleted/2020-01-01" })
  end

  it "ships the Umami dump inside the archive" do
    allow(FileUtils).to receive(:cp).and_call_original

    described_class.new.call

    expect(FileUtils).to have_received(:cp).with(umami_dump, a_string_ending_with("snapshot/umami.sql.gz"))
  end

  it "reports a missing Umami dump but still uploads everything else" do
    FileUtils.rm_f(umami_dump)

    result = described_class.new.call

    expect(result).not_to be_success
    expect(result.message).to include("Umami dump missing")
    expect(result.remote_paths.size).to eq(2)
  end

  it "reports a stale Umami dump" do
    File.utime(2.days.ago.to_time, 2.days.ago.to_time, umami_dump)

    expect(described_class.new.call.message).to include("Umami dump older than")
  end

  context "when the database copy fails its integrity check" do
    let(:command_results) { { [ "sqlite3" ] => [ "*** in database main ***\nPage 3 is never used", true ] } }

    it "uploads the copy anyway and reports the failure" do
      result = described_class.new.call

      expect(result).not_to be_success
      expect(result.message).to include("Database integrity check: *** in database main ***")
      expect(result.remote_paths.size).to eq(2)
    end
  end

  context "when one destination is down" do
    let(:down_remote) { "pcloud-crypt" }

    it "still backs up to the other one and reports the failure" do
      result = described_class.new.call

      expect(result).not_to be_success
      expect(result.remote_paths).to eq([ "gdrive-crypt:production/#{today}.tar.gz" ])
      expect(result.message).to include("pcloud-crypt:production: rclone failed: pcloud-crypt unreachable")
      expect(ran?("rclone", "sync", "archive:circographe-originals", "gdrive-crypt:production/originals")).to be(true)
    end
  end

  context "when scheduled on staging" do
    let(:rails_env) { "staging" }

    it "backs up into the staging-test folder of each destination" do
      result = described_class.new.call

      expect(result.remote_paths).to eq([ "pcloud-crypt:staging-test/#{today}.tar.gz", "gdrive-crypt:staging-test/#{today}.tar.gz" ])
      expect(ran?("rclone", "sync", "archive:circographe-originals", "pcloud-crypt:staging-test/originals")).to be(true)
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
      expect(ran?("rclone", "sync")).to be(false)
    end
  end

  it "refuses to run in other environments" do
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("development"))

    expect(described_class.new.call).not_to be_success
    expect(commands).to be_empty
  end

  context "when the sync fails" do
    let(:command_results) { { [ "rclone", "sync" ] => [ "boom", false ] } }

    it "reports a failure" do
      result = described_class.new.call

      expect(result).not_to be_success
      expect(result.message).to include("rclone failed: boom")
    end
  end
end
