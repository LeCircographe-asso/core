# frozen_string_literal: true

require "rails_helper"

RSpec.describe StagingAuth do
  let(:app) do
    lambda do |_env|
      [ 200, { "Content-Type" => "text/plain" }, [ "OK" ] ]
    end
  end

  subject(:middleware) { described_class.new(app) }

  def call_with(path, method: "GET", host: "staging.lecircographe.fr")
    env = Rack::MockRequest.env_for(
      path,
      method: method,
      "HTTP_HOST" => host
    )
    middleware.call(env)
  end

  before do
    ENV["STAGING_PASSWORD"] = "secret"
  end

  after do
    ENV.delete("STAGING_PASSWORD")
  end

  context "when request targets staging host" do
    it "returns 401 for / without credentials" do
      status, = call_with("/")
      expect(status).to eq(401)
    end

    it "answers with a styled page that needs no other file" do
      _status, headers, body = call_with("/")

      expect(headers["Content-Type"]).to eq("text/html; charset=utf-8")
      expect(body.join).to include("<style>", "Accès réservé")
      expect(body.join).not_to match(/<link|<script|src=/)
    end

    it "allows /up without credentials" do
      status, = call_with("/up")
      expect(status).to eq(200)
    end

    it "allows GET /manifest.json without credentials" do
      status, = call_with("/manifest.json")
      expect(status).to eq(200)
    end

    it "allows HEAD /manifest without credentials" do
      status, = call_with("/manifest", method: "HEAD")
      expect(status).to eq(200)
    end

    it "allows GET /service-worker.js without credentials" do
      status, = call_with("/service-worker.js")
      expect(status).to eq(200)
    end

    it "lets the right user and password through, and nothing else" do
      basic = ->(user, password) { { "HTTP_AUTHORIZATION" => "Basic #{Base64.strict_encode64("#{user}:#{password}")}" } }
      call = ->(headers) { middleware.call(Rack::MockRequest.env_for("/", "HTTP_HOST" => "staging.lecircographe.fr", **headers)).first }

      expect(call.(basic.("staging", "secret"))).to eq(200)
      expect(call.(basic.("staging", "secreT"))).to eq(401)
      expect(call.(basic.("other", "secret"))).to eq(401)
      expect(call.(basic.("staging", ""))).to eq(401)
    end

    it "refuses everyone when no staging password is set" do
      ENV.delete("STAGING_PASSWORD")
      env = Rack::MockRequest.env_for("/", "HTTP_HOST" => "staging.lecircographe.fr",
                                           "HTTP_AUTHORIZATION" => "Basic #{Base64.strict_encode64("staging:")}")

      expect(middleware.call(env).first).to eq(401)
    end
  end

  context "when host is not staging" do
    it "passes through without auth" do
      status, = call_with("/", host: "www.example.com")
      expect(status).to eq(200)
    end
  end
end
