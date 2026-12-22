# frozen_string_literal: true

require "rails_helper"

# Le mailer de production est branché (Mailjet, compte Circographe) mais éteint tant que le parcours
# email n'est pas validé en staging : ces specs verrouillent ce choix et la séparation des clés.
RSpec.describe "Mailer delivery configuration by environment" do
  def env_file(name) = Rails.root.join("config/environments/#{name}.rb").read

  describe "sender" do
    around do |example|
      original = ActionMailer::Base.default_params
      example.run
    ensure
      ActionMailer::Base.default_params = original
    end

    it "comes from the environment configuration, for every mailer" do
      ActionMailer::Base.default_options = { from: "sender@example.org" }
      mailers = [ UserMailer, PasswordsMailer, AccountActivationMailer, DonationMailer, ContactMailer ]

      expect(mailers.map { |mailer| mailer.default_params[:from] }).to all(eq("sender@example.org"))
    end
  end

  describe "production" do
    it "sends nothing unless MAILER_DELIVERIES_ENABLED is explicitly \"true\"" do
      expect(env_file("production")).to include(
        'config.action_mailer.perform_deliveries = ENV.fetch("MAILER_DELIVERIES_ENABLED", "false") == "true"'
      )
    end

    it "ships with deliveries on in the Kamal config, behind the audience guard" do
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("PRODUCTION_SERVER_IP").and_return("127.0.0.1")
      deploy = YAML.safe_load(ERB.new(Rails.root.join("config/deploy.production.yml").read).result, aliases: true)

      expect(deploy.dig("env", "clear", "MAILER_DELIVERIES_ENABLED")).to be(true)
      expect(env_file("production")).to include('config.action_mailer.interceptors = %w[MailAudienceGuard]', "config.x.mail_audience_guard = true")
    end

    it "uses the production Mailjet keys, never the sandbox ones" do
      source = env_file("production")

      expect(source).to include("credentials.dig(:mailjet, :production, :api_key)")
      expect(source).not_to include(":sandbox")
    end

    it "sends from a fixed, validated address — not from local .env" do
      source = env_file("production")

      expect(source).to include("config.action_mailer.default_options = { from: config.x.mailer_sender }")
      expect(source).not_to match(/ENV.{0,40}MAILER_FROM/)
      # Built in application.rb from config/association.yml (name + noreply_email).
      expect(Rails.configuration.x.mailer_sender).to eq("Le Circographe <no-reply@lecircographe.fr>")
    end

    it "routes contact form notifications to the association inbox in the deployed config" do
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("PRODUCTION_SERVER_IP").and_return("127.0.0.1")
      deploy = YAML.safe_load(ERB.new(Rails.root.join("config/deploy.production.yml").read).result, aliases: true)

      expect(deploy.dig("env", "clear")).to include("CONTACT_EMAIL_GENERAL" => "contact@lecircographe.fr")
    end
  end

  describe "development" do
    it "never sends: mails are shown in Letter Opener Web" do
      expect(env_file("development")).to include("config.action_mailer.delivery_method = :letter_opener_web")
      expect(env_file("development")).not_to include("smtp_settings")
    end
  end

  describe "staging" do
    it "uses the sandbox Mailjet keys, never the production ones" do
      source = env_file("staging")

      expect(source).to include("credentials.dig(:mailjet, :sandbox, :api_key)")
      expect(source).not_to include(":production")
    end

    it "sends from MAILER_FROM (validated on the sandbox account), set via Kamal — not local .env" do
      source = env_file("staging")

      # .presence: Kamal passes MAILER_FROM as "" when the secret is missing, which must not become an empty sender.
      expect(source).to include('config.action_mailer.default_options = { from: ENV["MAILER_FROM"].presence || config.x.mailer_sender }')

      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("STAGING_SERVER_IP").and_return("127.0.0.1")
      deploy = YAML.safe_load(ERB.new(Rails.root.join("config/deploy.staging.yml").read).result, aliases: true)
      expect(deploy.dig("env", "clear")).to include("MAILER_FROM", "CONTACT_EMAIL_GENERAL" => "contact@lecircographe.fr")
    end
  end
end
