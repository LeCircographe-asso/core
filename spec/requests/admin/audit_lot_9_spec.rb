# frozen_string_literal: true

require "rails_helper"

# Decisions of 2026-12-22 on the audit (issue #895), one example or two each.
RSpec.describe "Audit fixes, lot 9", type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  describe "a closed register" do
    let(:person) { create(:person, :with_circus_membership) }
    let(:list) { create(:attendance_list, status: :close) }

    it "takes no check-in, and says why" do
      result = Attendances::Creator.new(person_id: person.id, attendance_list_id: list.id).call

      expect(result).not_to be_success
      expect(result.message).to eq(I18n.t("services.errors.attendance_list_not_open", name: list.name))
      expect(list.attendances).to be_empty
    end

    it "takes check-ins again once reopened" do
      list.update!(status: :open)

      expect(Attendances::Creator.new(person_id: person.id, attendance_list_id: list.id).call).to be_success
    end
  end
  describe "room requests whose dates are over", :room_booking_enabled do
    let!(:past) { create(:room_booking, project_name: "Projet d'hier", status: :received, starts_on: 9.days.ago, ends_on: 8.days.ago) }
    let!(:coming) { create(:room_booking, project_name: "Projet de demain", status: :received, starts_on: 8.days.from_now, ends_on: 9.days.from_now) }

    it "leave the open list and the menu badge, and are listed under the past ones" do
      expect(RoomBooking.awaiting_answer).to contain_exactly(coming)

      get admin_room_bookings_path(filter: "open")
      expect(CGI.unescapeHTML(response.body)).to include("Projet de demain")
      expect(CGI.unescapeHTML(response.body)).not_to include("Projet d'hier")

      get admin_room_bookings_path(filter: "past")
      expect(CGI.unescapeHTML(response.body)).to include("Projet d'hier")
    end
  end
  describe "a volunteer's menu" do
    before { login_as(create(:user, :volunteer)) }

    it "leads to the prices and the opening hours, both read-only" do
      get admin_opening_hours_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(%(href="#{admin_hubs_memberships_path}"), %(href="#{admin_opening_hours_path}"))
      expect(response.body).not_to include(%(href="#{edit_admin_opening_hours_path}"))

      get admin_hubs_memberships_path
      expect(response).to have_http_status(:success)
      expect(response.body).not_to include(new_admin_contribution_formula_path)
    end
  end
end
