# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Audiences", type: :request do
  let(:client) { instance_double(Umami::Client) }
  let(:page) { Nokogiri::HTML5(response.body) }

  before do
    Rails.cache.clear
    allow(Umami).to receive_messages(api_key: "umami_test", sites: %w[production staging])
    allow(Umami).to receive(:website_id) { |site| "#{site}-id" }
    allow(Umami::Client).to receive(:new).and_return(client)
    allow(client).to receive(:get) { |path, params| umami_answer(path, params) }
  end

  after { Rails.cache.clear }

  def umami_answer(path, params)
    case path[%r{[^/]+\z}]
    when "stats"
      figures = params[:tag] ? [ 4, 5 ] : [ 1234, 2500 ]
      { "visitors" => figures.first, "pageviews" => figures.last, "comparison" => { "visitors" => 800, "pageviews" => 900 } }
    when "pageviews"
      point = { "x" => "#{Date.current.iso8601}T00:00:00Z", "y" => 7 }
      { "pageviews" => [ point.merge("y" => 9) ], "sessions" => [ point ] }
    when "metrics"
      { "path" => [ { "x" => "/<b>horaires</b>", "y" => 12 } ],
        "referrer" => [ { "x" => "", "y" => 6 }, { "x" => "google.com", "y" => 2 } ],
        "event" => [ { "x" => "unknown", "y" => 9 }, { "x" => "ticketing", "y" => 3 } ] }.fetch(params[:type])
    end
  end

  it "is for super admins only" do
    get admin_audience_path
    expect(response).to have_http_status(:redirect)

    %i[volunteer admin].each do |role|
      login_as(create(:user, role))

      get admin_audience_path
      expect(response).to redirect_to(admin_dashboard_index_path)

      get admin_dashboard_index_path
      expect(response.body).not_to include(admin_audience_path)
    end
    expect(client).not_to have_received(:get)
  end

  context "when signed in as a super admin" do
    before { login_as(create(:user, :super_admin)) }

    it "shows the figures, maintenance visits apart, and one row per day" do
      get admin_audience_path, params: { period: 7 }

      expect(page.at_css("#audience_visitors").text).to include("800")
      expect(page.at_css("#audience_visitors").text.gsub(/[^\d]/, "")).to start_with("1234")
      expect(page.at_css("#audience_maintenance").text).to include("4", "5 pages vues")
      rows = page.css("details tbody tr")
      expect(rows.size).to eq(7)
      expect(rows.first.css("td").map(&:text)).to eq(%w[7 9])
      expect(rows.last.css("td").map(&:text)).to eq(%w[0 0])
      expect(page.at_css("#top_pages").text).to include("/<b>horaires</b>")
      expect(page.at_css("#top_referrers").text).to include("Accès direct ou inconnu", "google.com")
      clicks = page.css("#clicks tbody tr").map { |row| row.text.squish }
      expect(clicks.size).to eq(Umami::EVENTS.size)
      expect(clicks.first).to eq("Billetterie d'un événement 3")
      expect(clicks).to include("WhatsApp 0")
      expect(page.at_css(".admin-sidebar a[href='#{admin_audience_path}']")).to be_present
    end

    it "reads the chosen site, and ignores unknown parameters" do
      get admin_audience_path, params: { site: "staging", period: 90 }
      expect(client).to have_received(:get).with("/api/websites/staging-id/stats", hash_including(:startAt)).at_least(:once)

      get admin_audience_path, params: { site: "../users", period: "9999" }
      expect(client).to have_received(:get).with("/api/websites/production-id/stats", hash_including(:startAt)).at_least(:once)
      expect(page.css("details tbody tr").size).to eq(30)
    end

    it "asks Umami once per period while the figures are fresh" do
      2.times { get admin_audience_path }

      expect(client).to have_received(:get).exactly(6).times
    end

    it "stays up when Umami is down, and recovers without waiting for the cache" do
      allow(client).to receive(:get).and_raise(Umami::Client::Error, "down")
      get admin_audience_path
      expect(response).to have_http_status(:ok)
      expect(page.at_css("main [role='status'], [role='status']").text).to include("Umami ne répond pas")

      allow(client).to receive(:get) { |path, params| umami_answer(path, params) }
      get admin_audience_path
      expect(Nokogiri::HTML5(response.body).at_css("#audience_visitors")).to be_present
    end

    it "says when the key is refused or missing" do
      allow(client).to receive(:get).and_raise(Umami::Client::AccessDenied, "401")
      get admin_audience_path
      expect(response.body).to include("la clé API est révoquée")

      allow(Umami).to receive(:api_key).and_return(nil)
      get admin_audience_path
      expect(response.body).to include("pas encore configurées")
    end
  end
end
