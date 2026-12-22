# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Events", type: :request do
  describe "GET /events/:id" do
    context "when the event is a draft" do
      let(:event) { create(:event, status: :draft) }

      it "returns 404 for an anonymous visitor" do
        get event_path(event)
        expect(response).to have_http_status(:not_found)
      end

      it "is visible to an admin previewing it" do
        login_as(create(:user, :admin))

        get event_path(event)
        expect(response).to have_http_status(:success)
      end
    end

    context "when the event is published" do
      let(:event) { create(:event, status: :published) }

      it "returns 200 for an anonymous visitor" do
        get event_path(event)
        expect(response).to have_http_status(:success)
      end

      it "shows prices, capacity and the external booking link" do
        event.update!(price_cents: 1000, reduced_price_cents: 700, capacity: 40,
                      ticketing_url: "https://www.helloasso.com/associations/circographe/evenements/gala")

        get event_path(event)

        expect(response.body).to include("10,00 €", "7,00 €", I18n.t("events.booking.capacity", count: 40),
                                         'href="https://www.helloasso.com/associations/circographe/evenements/gala"')
      end

      it "stops offering to book once the event is over" do
        event.update!(date: 2.days.ago, ends_at: nil, ticketing_url: "https://www.helloasso.com/associations/circographe/evenements/gala")

        get event_path(event)

        page = Nokogiri::HTML(response.body).at_css("main")
        expect(page.text).to include(I18n.t("events.show.over"))
        expect(page.css("a[href*='helloasso.com'], a[href='#{new_session_path}']")).to be_empty
      end

      it "gives the address of the association when no place is set" do
        event.update!(location: nil)

        get event_path(event)

        expect(CGI.unescapeHTML(response.body)).to include(AssociationProfile.address)
      end

      it "publishes schema.org Event data for search engines" do
        event.update!(category: :show, location: "Chapiteau", price_cents: 1200,
                      ticketing_url: "https://www.helloasso.com/associations/circographe/evenements/gala")

        get event_path(event)

        json = Nokogiri::HTML(response.body).at_css('script[type="application/ld+json"]').text
        data = JSON.parse(json)
        expect(data).to include("@type" => "Event", "name" => event.name, "startDate" => event.date.iso8601)
        expect(data["location"]).to include("name" => "Chapiteau", "address" => "Chapiteau")
        expect(data["offers"].first).to include("price" => "12.00", "priceCurrency" => "EUR",
                                                "url" => "https://www.helloasso.com/associations/circographe/evenements/gala")
        expect(response.body).to include(I18n.t("events.categories.show"))
      end

      it "says free when no price is set" do
        get event_path(event)

        expect(response.body).to include(I18n.t("events.booking.free"))
        expect(response.body).not_to include("#{I18n.t("events.booking.book")}</a>")
      end
    end
  end

  describe "GET /events/upcoming" do
    it "excludes drafts" do
      draft = create(:event, :upcoming, status: :draft)
      published = create(:event, :upcoming, status: :published)

      get upcoming_events_path

      expect(response.body).to include(published.title)
      expect(response.body).not_to include(draft.title)
    end
  end
end
