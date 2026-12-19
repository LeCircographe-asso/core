# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin group offers", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:volunteer) { create(:user, :volunteer) }
  let!(:circus) { create(:membership_type, category: :circus, price_cents: 1000) }

  before { login_as(admin) }

  def page = Nokogiri::HTML(response.body)

  it "creates an offer, shown on the prices page, the front desk and the public page" do
    post admin_group_offers_path, params: { group_offer: { name: "Famille de 4", membership_category_id: circus.membership_category_id, people_count: "4", price_euros: "30" } }
    expect(GroupOffer.last).to have_attributes(price_cents: 3000, effective_from: Date.current, version: 1)

    get admin_hubs_memberships_path
    expect(page.at_css("section[aria-labelledby=groups-heading] article").text.squish).to include("Famille de 4 30 €", "4 personnes · adhésion Cirque", "Soit 7,50 € par personne")
    get admin_front_desk_path
    expect(page.at_css("[data-front-desk-cart-target=groupOffers]").attributes).to include("hidden")
    expect(page.at_css("[data-people-count='4']").text.squish).to include("Famille de 4 — 30,00 €")
    get adhesion_path
    expect(response.body).to include("Famille de 4 (4 personnes) — 30 €")
  end

  it "shows why an offer is refused" do
    post admin_group_offers_path, params: { group_offer: { name: "Trop bas", membership_category_id: circus.membership_category_id, people_count: "4", price_euros: "3" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(page.at_css("[role=alert]").text).to include("au moins 1 € par personne, soit 4 €")
  end

  it "renames, changes the price, archives and puts back on sale" do
    offer = create(:group_offer, name: "Famille")
    get edit_admin_group_offer_path(offer)
    expect(response).to have_http_status(:success)

    patch admin_group_offer_path(offer), params: { group_offer: { name: "Fratrie", people_count: "9" } }
    expect(offer.reload).to have_attributes(name: "Fratrie", people_count: 3)
    post change_price_admin_group_offer_path(offer), params: { price: "24" }
    expect(offer.reload.price_cents).to eq(2400)
    post change_price_admin_group_offer_path(offer), params: { price: "1" }
    expect(flash[:alert]).to include("au moins 1 € par personne")
    expect(offer.reload.price_cents).to eq(2400)

    post archive_admin_group_offer_path(offer)
    get admin_hubs_memberships_path
    expect(page.at_css("#main-content details").text).to include("Fratrie")
    post unarchive_admin_group_offer_path(offer)
    expect(offer.reload).to be_current_version
    expect { delete admin_group_offer_path(offer) }.to change(GroupOffer, :count).by(-1)
  end

  it "is closed to volunteers, who can only read the prices" do
    offer = create(:group_offer)
    login_as(volunteer)

    get new_admin_group_offer_path
    expect(response).to redirect_to(admin_dashboard_index_path)
    expect { post archive_admin_group_offer_path(offer) }.not_to(change { offer.reload.effective_until })
    get admin_group_offer_path(offer)
    expect(response).to redirect_to(admin_hubs_memberships_path)
  end
end
