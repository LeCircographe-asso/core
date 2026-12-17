# frozen_string_literal: true

require "rails_helper"

# config/initializers/litestream.rb : chaque environnement lit sa propre section litestream.<env>.
RSpec.describe "Litestream configuration" do
  around do |example|
    saved = %i[replica_bucket replica_key_id replica_access_key replica_region replica_endpoint username password]
            .index_with { |key| Litestream.class_variable_get(:"@@#{key}") }
    example.run
  ensure
    saved.each { |key, value| Litestream.class_variable_set(:"@@#{key}", value) }
  end

  def load_initializer(env)
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new(env))
    load Rails.root.join("config/initializers/litestream.rb")
    Rails.application.config.litestream.each { |key, value| Litestream.public_send(:"#{key}=", value) }
  end

  it "uses the staging bucket on staging and the production bucket in production" do
    sections = { staging: { replica_bucket: "litestream-staging", dashboard_password: "s" },
                 production: { replica_bucket: "litestream-prod", dashboard_password: "p" } }
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:litestream, anything) { |_, env| sections[env] }

    load_initializer("staging")
    expect(Rails.application.config.litestream.replica_bucket).to eq("litestream-staging")

    load_initializer("production")
    expect(Rails.application.config.litestream.replica_bucket).to eq("litestream-prod")
    expect(Rails.application.config.litestream.password).to eq("p")
  end

  it "stays empty, without raising, when the environment has no section" do
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:litestream, anything).and_return(nil)

    expect { load_initializer("staging") }.not_to raise_error
    expect(Rails.application.config.litestream.replica_bucket).to be_nil
  end
end
