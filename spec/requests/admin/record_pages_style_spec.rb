# frozen_string_literal: true

require "rails_helper"

# Every record of the back office opens on the same banner as the lists, with its own name as the title.
RSpec.describe "Admin record pages", :room_booking_enabled, type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:membership) { create(:membership, :active, :current, membership_type: create(:membership_type, :circus, name: "Adhésion Cirque")) }

  def page = Nokogiri::HTML(response.body)

  it "share the same banner, titled with the name of the record" do
    login_as(admin)
    message = ContactMessage.create!(name: "Grace Hopper", email: "grace@example.com", category: "general", body: "Bonjour")
    formula = create(:contribution_formula, name: "Mensuel", duration: nil, duration_value: 1, duration_unit: "month", membership_type: membership.membership_type)
    records = {
      admin_attendance_list_path(create(:attendance_list, name: "Entraînement du lundi")) => "Entraînement du lundi",
      admin_blog_path(Blog.create!(title: "Nouvelle saison", content: "Texte")) => "Nouvelle saison",
      admin_contact_message_path(message) => "Grace Hopper",
      admin_room_booking_path(create(:room_booking, project_name: "Cie du Vent")) => "Cie du Vent",
      admin_membership_type_path(membership.membership_type) => "Adhésion Cirque",
      admin_contribution_formula_path(formula) => "Mensuel",
      admin_opening_hours_path => "Horaires d'ouverture",
      admin_front_desk_path => "Accueil"
    }

    aggregate_failures do
      records.each do |path, title|
        get path
        expect(response).to have_http_status(:success), path
        expect(page.css("h1").map { |h1| h1.text.squish }).to eq([ title ]), path
        expect(page.at_css("header.admin-page-header h1")).to be_present, path
        expect(page.css(".admin-breadcrumbs")).to be_present, path
        expect(response.body).not_to include("translation missing"), path
      end
    end
  end

  it "names the member in the page title, for screen readers too" do
    login_as(admin)
    get admin_member_path(membership.person)

    expect(page.css("h1").map { |h1| h1.text.squish }).to eq([ membership.person.full_name ])
  end

  it "shows what a price gives and its latest buyers, without an edit button for volunteers" do
    login_as(create(:user, :volunteer))
    get admin_membership_type_path(membership.membership_type)

    expect(page.at_css("#main-content").text.squish).to include("1 vente", membership.person.full_name, "Active")
    expect(page.css("#main-content a[href$='/edit']")).to be_empty

    blog = Blog.create!(title: "Nouvelle saison", content: "Texte")
    [ admin_blogs_path, admin_blog_path(blog) ].each do |path|
      get path
      expect(page.css("#main-content").text).to include("Nouvelle saison")
      expect(page.css("#main-content a[href$='/edit'], #main-content a[href$='/new'], #main-content input[value=delete]")).to be_empty, path
    end
  end
end
