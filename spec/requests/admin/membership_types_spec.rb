# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::MembershipTypes", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:volunteer) { create(:user, :volunteer) }

  before { login_as(admin) }

  describe "GET /admin/membership_types/new" do
    it "offers the memberships and rates of the catalogue" do
      [ MembershipCategory.for_key(:circus), Rate.for_key(:standard), Rate.for_key(:reduced) ]
      get new_admin_membership_type_path

      expect(response).to have_http_status(:success)
      expect(Nokogiri::HTML(response.body).css("#main-content option").map(&:text)).to include("Cirque", "Plein", "Réduit")
    end

    it "is forbidden for a volunteer" do
      login_as(volunteer)
      get new_admin_membership_type_path

      expect(response).to redirect_to(admin_dashboard_index_path)
    end
  end

  describe "GET /admin/membership_types" do
    it "shows each price under its rate" do
      create(:membership_type, :circus, name: "Adhésion Cirque Solidaire", rate_kind: "reduced")

      get admin_hubs_memberships_path

      expect(response).to have_http_status(:success)
      expect(Nokogiri::HTML(response.body).css("article li").map { |li| li.text.squish }).to include(/Réduit/)
    end

    it "shows prices in euros and counts in French" do
      membership_type = create(:membership_type, name: "Adhésion Prix Test", price_cents: 750)
      create_list(:membership, 2, membership_type:)

      get admin_hubs_memberships_path

      row = Nokogiri::HTML(response.body).at_css("article li")
      expect(row.text.squish).to include("7,50 €", "2 adhésions")
      expect(response.body).not_to include("7.5€")
    end

    it "lists archived versions with an unarchive button and a link to each one" do
      membership_type = create(:membership_type, name: "Adhésion Archivée Test")
      membership_type.archive!(user: admin)

      get admin_hubs_memberships_path

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#main-content details summary").text).to include("Historique (1 version archivée)")
      expect(page.at_css(%(form[action="#{unarchive_admin_membership_type_path(membership_type)}"]))).to be_present
      expect(page.at_css(%(details a[href="#{admin_membership_type_path(membership_type)}"]))).to be_present
    end

    it "offers delete only for a type nobody has bought" do
      unused = create(:membership_type, name: "Adhésion Jamais Vendue")
      used = create(:membership_type, name: "Adhésion Déjà Vendue")
      create(:membership, membership_type: used)

      deletable = [ unused, used ].select do |type|
        get edit_admin_membership_type_path(type)
        Nokogiri::HTML(response.body).at_css(%(form[action="#{admin_membership_type_path(type)}"] input[name="_method"][value="delete"]))
      end
      expect(deletable).to eq([ unused ])
    end
  end

  describe "POST /admin/membership_types" do
    it "creates the price of a membership at a rate" do
      post admin_membership_types_path, params: {
        membership_type: {
          membership_category_id: MembershipCategory.for_key(:circus).id,
          rate_id: Rate.for_key(:reduced).id,
          price_euros: "17.00"
        }
      }

      membership_type = MembershipType.order(:created_at).last

      expect(response).to redirect_to(admin_hubs_memberships_path)
      expect(membership_type).to have_attributes(name: "Adhésion Cirque - Réduit", membership_category: MembershipCategory.for_key(:circus), rate: Rate.for_key(:reduced), price_cents: 1700)
    end
  end

  describe "PATCH /admin/membership_types/:id" do
    it "updates the description" do
      membership_type = create(:membership_type, description: "Old description")

      patch admin_membership_type_path(membership_type), params: {
        membership_type: { description: "New description" }
      }

      expect(response).to redirect_to(admin_hubs_memberships_path)
      expect(membership_type.reload.description).to eq("New description")
    end

    it "ignores structural/pricing fields — they only go through #change_price" do
      membership_type = create(:membership_type, price_cents: 1000, category: "basic", rate_kind: "standard")

      patch admin_membership_type_path(membership_type), params: {
        membership_type: { price_cents: 9999, membership_category_id: MembershipCategory.for_key(:circus).id, rate_id: Rate.for_key(:reduced).id }
      }

      membership_type.reload
      expect(membership_type.price_cents).to eq(1000)
      expect(membership_type.membership_category.key).to eq("basic")
      expect(membership_type.rate).to be_standard
    end
  end

  describe "POST /admin/membership_types/:id/change_price" do
    it "merges the price in place when the type was never sold" do
      membership_type = create(:membership_type, price_cents: 1000)

      expect do
        post change_price_admin_membership_type_path(membership_type), params: { price: "15.00", reason: "Correction" }
      end.not_to change(MembershipType, :count)

      expect(response).to redirect_to(admin_hubs_memberships_path)
      expect(membership_type.reload.price_cents).to eq(1500)
    end

    it "creates a new version when the type has already been sold" do
      membership_type = create(:membership_type, price_cents: 1000)
      create(:membership, membership_type: membership_type)

      expect do
        post change_price_admin_membership_type_path(membership_type), params: { price: "15.00" }
      end.to change(MembershipType, :count).by(1)

      expect(membership_type.reload.price_cents).to eq(1000)
      expect(MembershipType.current_versions.find_by(name: membership_type.name).price_cents).to eq(1500)
    end
  end

  describe "POST /admin/membership_types/:id/archive" do
    it "closes the version and moves it from the catalog listing to the archived list" do
      membership_type = create(:membership_type, name: "Adhésion Test Archive")

      post archive_admin_membership_type_path(membership_type)

      expect(response).to redirect_to(admin_hubs_memberships_path)
      expect(membership_type.reload.current_version?).to be false

      get admin_hubs_memberships_path
      expect(assigns(:prices).values.flatten).not_to include(membership_type)
      expect(assigns(:archived_types)).to include(membership_type)
    end

    it "is forbidden for a volunteer" do
      membership_type = create(:membership_type, name: "Adhésion Test Archive")
      login_as(volunteer)

      post archive_admin_membership_type_path(membership_type)

      expect(membership_type.reload.current_version?).to be true
    end
  end

  describe "POST /admin/membership_types/:id/unarchive" do
    it "reopens the version and moves it back to the catalog listing" do
      membership_type = create(:membership_type, name: "Adhésion Test Unarchive")
      membership_type.archive!(user: admin)

      post unarchive_admin_membership_type_path(membership_type)

      expect(response).to redirect_to(admin_hubs_memberships_path)
      expect(membership_type.reload.current_version?).to be true

      get admin_hubs_memberships_path
      expect(assigns(:prices).values.flatten).to include(membership_type)
      expect(assigns(:archived_types)).not_to include(membership_type)
    end

    it "refuses when the membership already has another price at this rate, whatever its name" do
      former = create(:membership_type, name: "Ancien nom", category: :circus)
      former.archive!(user: admin)
      create(:membership_type, name: "Nouveau nom", category: :circus)

      post unarchive_admin_membership_type_path(former)

      expect(former.reload.current_version?).to be false
      expect(flash[:alert]).to include("a déjà un prix en vigueur à ce tarif")
    end

    it "is forbidden for a volunteer" do
      membership_type = create(:membership_type, name: "Adhésion Test Unarchive")
      membership_type.archive!(user: admin)
      login_as(volunteer)

      post unarchive_admin_membership_type_path(membership_type)

      expect(membership_type.reload.current_version?).to be false
    end
  end
end
