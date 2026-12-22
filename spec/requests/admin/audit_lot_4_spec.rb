# frozen_string_literal: true

require "rails_helper"

# Small fixes from the audit of 2026-12-21 (issue #895), one example each.
RSpec.describe "Audit fixes, lot 4", type: :request do
  before { login_as(create(:user, :admin)) }

  it "says that the requester will not be told when emails cannot leave, instead of offering it", :room_booking_enabled do
    booking = create(:room_booking)
    allow(MailAudienceGuard).to receive(:team_only?).and_return(true)

    get admin_room_booking_path(booking)

    expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.room_bookings.emails_blocked"))
    expect(response.body).not_to include(notify_requester_admin_room_booking_path(booking))
  end

  it "links the attendance search from the attendance lists page" do
    get admin_attendance_lists_path

    expect(response.body).to include(%(href="#{admin_attendances_path}"))
  end

  it "refuses a volunteer before the form is shown, for what only an admin may correct", :aggregate_failures do
    login_as(create(:user, :volunteer))
    person = create(:person, :with_circus_membership)
    payment = create(:payment, person:, status: :success)

    get edit_admin_payment_path(payment)
    expect(response).to redirect_to(admin_dashboard_index_path)

    patch change_admin_member_number_path(person), params: { member_number: "26C999" }
    expect(response).to redirect_to(admin_dashboard_index_path)

    get edit_admin_member_profile_path(person)
    expect(response).to have_http_status(:success) # volunteers may edit a profile
  end
end
