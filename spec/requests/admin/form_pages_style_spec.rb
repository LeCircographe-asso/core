# frozen_string_literal: true

require "rails_helper"

# Every form page of the back office opens on the same banner as the lists and the records.
RSpec.describe "Admin form pages", :room_booking_enabled, type: :request do
  let(:admin) { create(:user, :super_admin) }
  let(:circus) { create(:membership_type, :circus, name: "Adhésion Cirque") }
  let(:membership) { create(:membership, :active, :current, membership_type: circus) }

  def page = Nokogiri::HTML(response.body)

  it "share the same banner, with one title and a breadcrumb" do
    login_as(admin)
    list = create(:attendance_list)
    blog = Blog.create!(title: "Nouvelle saison", content: "Texte")
    member = create(:user, person: membership.person).person
    paths = [
      new_admin_attendance_list_path, edit_admin_attendance_list_path(list), new_admin_attendance_list_attendance_path(list),
      new_admin_blog_path, edit_admin_blog_path(blog), new_admin_event_path, edit_admin_event_path(create(:event)),
      new_admin_gallery_album_path, edit_admin_gallery_album_path(GalleryAlbum.create!(title: "Album")),
      new_admin_room_booking_path, edit_admin_room_booking_path(create(:room_booking)), edit_admin_notepad_path,
      new_admin_member_path, edit_admin_member_profile_path(member), edit_admin_member_account_path(member),
      new_admin_membership_payment_path(membership), edit_admin_opening_hours_path, admin_sumup_trial_path,
      edit_admin_membership_type_path(circus),
      edit_admin_contribution_formula_path(create(:contribution_formula, :pack10, membership_type: circus))
    ]

    aggregate_failures do
      paths.each do |path|
        get path
        expect(response).to have_http_status(:success), path
        expect(page.css("h1").size).to eq(1), path
        expect(page.at_css("header.admin-page-header h1")&.text).to be_present, path
        expect(page.css(".admin-breadcrumbs")).to be_present, path
        expect(response.body).not_to match(/translation missing/i), path
      end
    end
  end

  it "keeps the saved name in the title when a price is refused, and says why" do
    login_as(admin)
    patch admin_membership_type_path(circus), params: { membership_type: { name: "" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(page.at_css("h1").text.squish).to eq("Adhésion Cirque")
    expect(page.at_css("#main-content [role=alert]").text).to be_present
  end

  it "offers to delete an attendance list only to those who can" do
    list = create(:attendance_list)
    { admin => 1, create(:user, :volunteer) => 0 }.each do |user, buttons|
      login_as(user)
      get edit_admin_attendance_list_path(list)
      expect(page.css("#main-content input[name=_method][value=delete]").size).to eq(buttons)
    end
  end
end
