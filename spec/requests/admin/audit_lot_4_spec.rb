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
end
