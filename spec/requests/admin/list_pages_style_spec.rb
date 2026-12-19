# frozen_string_literal: true

require "rails_helper"

# One look for every list of the back office: the same title banner, and violet for what is selected.
RSpec.describe "Admin list pages", :room_booking_enabled, type: :request do
  before { login_as(create(:user, :super_admin)) }

  def page = Nokogiri::HTML(response.body)

  it "share the same title banner" do
    paths = %i[members payments attendance_lists attendances events blogs board_members partners faqs milestones gallery_photos hubs_pages
               hubs_memberships contact_messages room_bookings roles imports exports journal_entries bug_reports feature_flags health_reports duplicates audience]
            .map { |name| public_send("admin_#{name}_path") } << planning_admin_room_bookings_path

    aggregate_failures do
      paths.each do |path|
        get path
        expect(response).to have_http_status(:success), path
        expect(page.css("h1").size).to eq(1), path
        expect(page.at_css("header.admin-page-header h1")&.text).to be_present, path
        expect(page.css(".admin-breadcrumbs")).to be_present, path
      end
    end
  end

  it "show the current filter in violet, the others in green" do
    paths = [ admin_room_bookings_path(filter: "confirmed"), admin_contact_messages_path(status: "all"), admin_bug_reports_path,
              admin_payments_path(period: "year"), admin_attendance_lists_path(list_type: "event") ]

    aggregate_failures do
      paths.each do |path|
        get path
        pills = page.css("#main-content nav a.rounded-full")
        current, others = pills.partition { |pill| pill["aria-current"] }
        expect(current).to be_present, path
        expect(current.map { |pill| pill["class"] }).to all(include("bg-brand-accent")), path
        expect(others.map { |pill| pill["class"] }.grep(/bg-brand-accent/)).to be_empty, path
      end
    end
  end
end
