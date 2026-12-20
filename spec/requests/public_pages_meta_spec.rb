# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Public pages meta", type: :request do
  {
    "about" => "about", "gallery" => "gallery", "faq" => "faq", "contact_us" => "contact",
    "association" => "association", "news" => "news", "become_member" => "become_member",
    "terms" => "terms", "privacy_policy" => "privacy_policy"
  }.each do |page_id, key|
    it "gives #{page_id} its own description" do
      get page_path(page_id)

      description = Nokogiri::HTML(response.body).at('meta[name="description"]')["content"]
      expect(description).to eq(I18n.t("views.pages.#{key}.meta_description"))
      expect(description).not_to eq(I18n.t("layouts.application.description"))
    end
  end

  it "has one main heading on the legal pages" do
    %w[terms privacy_policy].each do |page_id|
      get page_path(page_id)
      expect(Nokogiri::HTML(response.body).css("main h1, h1").size).to eq(1), page_id
    end
  end

  it "puts the title of the legal pages and of the news in the hero, in French and in English" do
    %i[fr en].each do |locale|
      I18n.with_locale(locale) do
        [ page_path("terms"), page_path("privacy_policy"), newsletter_blogs_path ].each do |path|
          get path
          expect(Nokogiri::HTML(response.body).css(".public-hero-shell h1").size).to eq(1), "#{locale} #{path}"
        end
      end
    end
  end

  it "titles the upcoming events and newsletter unsubscribe pages" do
    get upcoming_events_path
    expect(response.body).to include("<title>#{I18n.t('events.upcoming.page_title')}</title>")
    expect(response.body).not_to include("utilisée par Turbo")

    get page_path("newsletter_unsubscribe_success")
    expect(response.body).to include("<title>#{I18n.t('views.pages.newsletter_unsubscribe_success.page_title')}</title>")
  end

  # The background is a dark photo: a text put straight on it, without a panel or a hero, cannot be read.
  it "keeps the titles of these two pages on a panel or a hero, with a way back" do
    get upcoming_events_path
    page = Nokogiri::HTML(response.body)
    expect(page.css("main").size).to eq(1)
    expect(page.at_css(".public-hero-shell h1").text).to eq(I18n.t("events.upcoming.heading"))

    get page_path("newsletter_unsubscribe_success")
    panel = Nokogiri::HTML(response.body).at_css("main .public-surface")
    expect(panel.at_css("h1").text).to eq(I18n.t("views.pages.newsletter_unsubscribe_success.heading"))
    expect(panel.at_css("a")["href"]).to eq(root_path)
  end

  it "names the browser tab of the sign-in pages" do
    get new_session_path
    expect(response.body).to include("<title>Se connecter</title>")

    get new_password_path
    expect(response.body).to include("<title>Mot de passe oublié</title>")
  end

  it "names an admin page without its own title after its last breadcrumb" do
    login_as(create(:user, :admin))
    get admin_partners_path

    expect(response.body).to include("<title>#{I18n.t('breadcrumbs.admin.partners.index')}</title>")
  end

  it "reads the opening hours only for the pages that show them" do
    expect_any_instance_of(PagesController).not_to receive(:current_opening_hours) # rubocop:disable RSpec/AnyInstance
    get page_path("association")
    expect(response).to have_http_status(:ok)
  end
end
