# frozen_string_literal: true

require "rails_helper"

# Lower part of the home page: today's hours, the week, the next event, the address.
RSpec.describe "Home page", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:page) { Nokogiri::HTML(response.body) }
  let(:today) { page.at_css("[data-today-hours]")&.text&.squish }

  it "shows today's hours above the week" do
    travel_to(Time.zone.local(2026, 12, 16, 12)) { get root_path } # a Wednesday

    expect(today).to eq("Aujourd'hui, mercredi 14:00 - 22:00")
  end

  it "says when the place is closed today" do
    travel_to(Time.zone.local(2026, 12, 14, 12)) { get root_path } # a Monday

    expect(today).to eq("Aujourd'hui, lundi Fermé")
  end

  it "leaves today's hours out during an exceptional closure" do
    ExceptionalClosure.current.update!(active: true, label: "Vacances")

    get root_path

    expect(today).to be_nil
    expect(response.body).to include("Vacances")
  end

  it "names an exceptional closure that has no label of its own" do
    ExceptionalClosure.current.update!(active: true, label: nil)

    get root_path

    expect(response.body).to include(I18n.t("views.shared.opening_hours.exceptional_closure"))
  end

  it "tells where to hear about the next event when none is planned" do
    get root_path

    expect(page.at_css("#events_upcoming a")["href"]).to eq(root_path(anchor: "newsletter-footer"))
  end

  it "shows the next event as a poster" do
    event = create(:event, :upcoming, status: :published)

    get upcoming_events_path, headers: { "Turbo-Frame" => "events_upcoming" }

    poster = page.at_css("#events_upcoming .event-poster")
    expect(poster.at_css("h2").text).to eq(event.title)
    expect(poster.at_css("a")["href"]).to eq(event_path(event))
    expect(poster.at_css("img")["loading"]).to eq("lazy")
  end

  it "reads the address from the association's settings" do
    get root_path

    expect(page.at_css("address").text).to include(AssociationProfile.street, AssociationProfile.postal_code, AssociationProfile.city)
  end
  it "offers the install once: its own card on the home page, the banner on the other pages" do
    get root_path
    expect(response.body).to include('data-controller="pwa-install"')
    expect(response.body).not_to include('id="pwa-install-banner"')

    get contact_path
    expect(response.body).to include('id="pwa-install-banner"')
  end
end
