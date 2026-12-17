# frozen_string_literal: true

require "rails_helper"

# Layout tag Umami (app/views/layouts/application.html.erb) : opt-in par environnement via
# ApplicationController#umami_website_id, limité au domaine public via data-domains.
RSpec.describe "Umami tracking script", type: :request do
  let(:website_id) { "6a944fd7-3168-4fdc-b1a9-735479b90af5" }

  it "is absent when no website is configured for the environment" do
    get root_path

    expect(response.body).not_to include("analytics.lecircographe.fr/script.js")
  end

  context "when a website is configured" do
    before do
      allow_any_instance_of(ApplicationController).to receive(:umami_website_id).and_return(website_id)
      allow_any_instance_of(ApplicationController).to receive(:umami_domain).and_return("staging.lecircographe.fr")
    end

    it "only counts visits on the environment's public host" do
      get root_path

      script = Nokogiri::HTML(response.body).at_css('script[src="https://analytics.lecircographe.fr/script.js"]')
      expect(script["data-website-id"]).to eq(website_id)
      expect(script["data-domains"]).to eq("staging.lecircographe.fr")
      expect(script.key?("defer")).to be(true)
    end

    it "leaves the counting to audience.js, on public pages only" do
      counted = lambda do |path|
        get path
        page = Nokogiri::HTML(response.body)
        [ page.at_css('meta[name="audience-page"]'), page.at_css("script[data-website-id]") ].map(&:present?)
      end

      %w[/ /contact /faq /actualites /registration/new].each { |path| expect(counted.call(path)).to eq([ true, true ]), path }
      expect(Nokogiri::HTML(response.body).at_css("script[data-website-id]")["data-auto-track"]).to eq("false")

      user = create(:user, :super_admin)
      private_paths = [ new_session_path, new_password_path, edit_password_path(user.generate_token_for(:account_setup)) ]
      private_paths.each { |path| expect(counted.call(path)).to eq([ false, false ]), path }
      login_as(user)
      [ user_path(user), settings_path, admin_dashboard_index_path, admin_members_path ].each do |path|
        expect(counted.call(path)).to eq([ false, false ]), path
      end
    end

    it "never records sessions, even on staging: real members are on screen" do
      allow(Rails.env).to receive(:staging?).and_return(true)

      get root_path

      expect(response.body).not_to include("recorder.js")
    end
  end

  it "only marks clicks that the audience page knows" do
    allow(FeatureFlag).to receive(:enabled?).and_call_original
    allow(FeatureFlag).to receive(:enabled?).with(:public_registration).and_return(true)
    event = create(:event, status: :published, date: 3.days.from_now, ticketing_url: "https://www.helloasso.com/x")

    marked = [ contact_path, event_path(event) ].flat_map do |path|
      get path
      Nokogiri::HTML(response.body).css("[data-audience-event]").pluck("data-audience-event")
    end

    expect(marked.uniq).to match_array(Umami::EVENTS)
  end

  it "derives the domain from the environment's public host" do
    allow(Rails.application.config.action_mailer).to receive(:default_url_options).and_return({ host: "lecircographe.fr" })

    expect(ApplicationController.new.send(:umami_domain)).to eq("lecircographe.fr")
  end
end
