# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Archive storage (config/storage.yml)" do
  def archive_service(env, flag: nil)
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new(env))
    allow(Rails.application.credentials).to receive(:dig).and_return({ bucket: "b", region: "fr-par" })
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("ARCHIVE_BUCKET_ENABLED").and_return(flag)
    YAML.safe_load(ERB.new(Rails.root.join("config/storage.yml").read).result).dig("archive", "service")
  end

  it "keeps staging on the local disk unless the bucket is enabled" do
    expect(archive_service("staging")).to eq("Disk")
    expect(archive_service("staging", flag: "false")).to eq("Disk")
    expect(archive_service("staging", flag: "true")).to eq("S3")
  end

  it "always uses the bucket in production" do
    expect(archive_service("production")).to eq("S3")
    expect(archive_service("production", flag: "false")).to eq("S3")
  end
end
