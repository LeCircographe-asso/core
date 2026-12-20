# frozen_string_literal: true

require "rails_helper"

# The Prices page and the catalogue an admin builds from it: memberships, rates, prices.
RSpec.describe "Admin prices page", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:volunteer) { create(:user, :volunteer) }
  let(:page) { Nokogiri::HTML(response.body) }
  let!(:circus) { create(:membership_type, category: :circus, price_cents: 1000) }

  before { login_as(admin) }

  def create_category(**attributes)
    post admin_membership_categories_path, params: { membership_category: { name: "Arts graphiques", training_access: "none", sold_at_events: "0", rank: "5", **attributes } }
  end

  it "shows one card per membership, with its prices by rate" do
    create(:membership_type, category: :circus, rate_kind: "reduced", price_cents: 700)

    get admin_hubs_memberships_path

    card = page.css("article").find { |article| article.text.include?("Adhésion Cirque") }
    expect(card.css("li").map { |li| li.text.squish }).to match([ /Plein.*10 €/, /Réduit.*7 €/ ])
  end

  it "lets a volunteer read the prices, without any button to change them" do
    login_as(volunteer)
    get admin_hubs_memberships_path

    expect(page.at_css("main").text).to include("10 €")
    expect(page.css("main a[href*='/new'], main a[href*='/edit']")).to be_empty
  end

  it "builds a membership, then its price, and sells it" do
    create_category
    category = MembershipCategory.find_by!(name: "Arts graphiques")
    expect(response).to redirect_to(new_admin_membership_type_path(membership_category_id: category.id))

    post admin_membership_types_path, params: { membership_type: { membership_category_id: category.id, rate_id: Rate.for_key(:standard).id, price_euros: "5" } }
    price = category.membership_types.sole
    expect(price).to have_attributes(name: "Adhésion Arts graphiques", price_cents: 500, effective_from: Date.current, version: 1)

    person = create(:person)
    expect(FrontDesk::TrainingVisit.new.membership_options(person)).to include([ price, :new ])
    create(:membership, :active, :current, person: person, membership_type: price)
    expect(person.reload).to have_attributes(can_buy_contribution_formulas?: false, basic_visitor?: false)
    expect(person.membership_purchase_kind(circus)).to eq(:upgrade)

    get adhesion_path
    expect(response.body).to include("Adhésion Arts graphiques", "5 €")
    get admin_members_path
    expect(page.css(".stat-card").map { |card| card.text.squish }).to include("Adhésions Arts graphiques 1")
  end

  it "opens contributions to a new membership that gives access to training" do
    create_category(name: "Aérien", training_access: "open", rank: "20")
    price = create(:membership_type, category: nil, membership_category: MembershipCategory.find_by!(name: "Aérien"))
    person = create(:membership, :active, :current, membership_type: price).person

    expect(person.can_buy_contribution_formulas?).to be true
    expect(price.number_type).to eq("CIRQUE")
    expect(MembershipCategory.training_names).to eq("Cirque ou Aérien")
  end

  it "adds a family rate, sold to everyone and shown on the public page" do
    post admin_rates_path, params: { rate: { name: "Famille", requires_reason: "0", rank: "20" } }
    family = Rate.find_by!(name: "Famille")
    post admin_membership_types_path, params: { membership_type: { membership_category_id: circus.membership_category_id, rate_id: family.id, price_euros: "8,50" } }

    price = MembershipType.find_by!(rate: family)
    expect(price).to have_attributes(name: "Adhésion Cirque - Famille", price_cents: 850, requires_reason?: false)
    get adhesion_path
    expect(response.body).to include("Tarif famille — 8,50 €")
  end

  it "keeps the full price first on the public page, whatever the display order of the rates" do
    family = Rate.create!(name: "Famille", rank: 1)
    Rate.for_key(:standard).update!(rank: 50)
    create(:membership_type, category: :circus, rate_kind: nil, rate: family, price_cents: 850)
    create(:contribution_formula, membership_type: circus, name: "Journée", duration: :day, price_cents: 400)
    create(:contribution_formula, membership_type: circus, name: "Journée famille", duration: :day, rate_kind: nil, rate: family, price_cents: 300)

    get adhesion_path

    rows = page.css("main li").map { |li| li.text.squish }
    expect(rows).to include(/Adhésion cirque.*Tarif famille — 8,50 € 10 €/)
    expect(rows.grep(/Séance libre|Journée/)).to match([ /Séance libre 4 €/, /Journée famille Tarif famille.*3 €/ ])
  end

  it "announces the lowest visitor price on the public page" do
    create(:membership_type, category: :basic, price_cents: 300)
    create(:membership_type, category: :basic, rate_kind: "reduced", price_cents: 100)

    get adhesion_path

    expect(page.css("main li").map { |li| li.text.squish }).to include(/Adhésion visiteur.*Tarif réduit — 1 € dès 1 €/)
  end

  it "shows an edited description on the public page, even for a built-in membership" do
    patch admin_membership_category_path(circus.membership_category), params: { membership_category: { description: "Salle ouverte tous les soirs" } }
    get adhesion_path

    expect(page.css("main li").map { |li| li.text.squish }).to include(/Adhésion Cirque Salle ouverte tous les soirs/)
  end

  it "filters the members by membership, from its counter" do
    member = create(:membership, :active, :current, membership_type: circus).person
    former = create(:membership, :expired, started_at: 1.year.ago, membership_type: circus).person
    visitor = create(:membership, :active, :current, membership_type: create(:membership_type, category: :basic)).person
    filter = "category_#{circus.membership_category_id}"

    get admin_members_path(filter: filter)

    expect(assigns(:people)).to include(member)
    expect(assigns(:people)).not_to include(former, visitor)
    expect(page.at_css(%([data-stat-type="#{filter}"])).text).to include("Adhésions Cirque")
    expect(page.at_css("select[name=filter] option[selected]")["value"]).to eq(filter)
  end

  it "refuses a second price for the same membership and rate" do
    expect do
      post admin_membership_types_path, params: { membership_type: { membership_category_id: circus.membership_category_id, rate_id: circus.rate_id, price_euros: "12" } }
    end.not_to change(MembershipType, :count)

    expect(page.at_css("[role=alert]").text).to include("Ce tarif a déjà un prix pour cette adhésion")
  end

  it "starts a new version when the same price was archived" do
    circus.update!(name: "Adhésion Cirque")
    circus.archive!(user: admin)
    post admin_membership_types_path, params: { membership_type: { membership_category_id: circus.membership_category_id, rate_id: circus.rate_id, price_euros: "12" } }

    expect(MembershipType.current_versions.find_by!(name: "Adhésion Cirque")).to have_attributes(version: 2, price_cents: 1200)
  end

  it "renames a membership everywhere but keeps what its buyers got" do
    patch admin_membership_category_path(circus.membership_category), params: { membership_category: { name: "Pratique" } }
    expect(MembershipType.category_name(:circus)).to eq("Pratique")
    get adhesion_path
    expect(page.css("main li").map { |li| li.text.squish }).to include(/Adhésion Pratique.*10 €/)

    patch admin_membership_category_path(circus.membership_category), params: { membership_category: { training_access: "none" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(circus.membership_category.reload).to be_opens_training
  end

  it "never deletes what is built in or in use" do
    [ admin_membership_category_path(circus.membership_category), admin_rate_path(Rate.for_key(:reduced)) ].each do |path|
      expect { delete path }.not_to change { [ MembershipCategory.count, Rate.count ] }
    end

    create_category
    expect { delete admin_membership_category_path(MembershipCategory.find_by!(name: "Arts graphiques")) }.to change(MembershipCategory, :count).by(-1)
  end

  it "is closed to volunteers" do
    login_as(volunteer)

    expect { create_category }.not_to change(MembershipCategory, :count)
    [ new_admin_membership_category_path, new_admin_rate_path, edit_admin_rate_path(circus.rate) ].each do |path|
      get path
      expect(response).to redirect_to(admin_dashboard_index_path)
    end
  end
end
