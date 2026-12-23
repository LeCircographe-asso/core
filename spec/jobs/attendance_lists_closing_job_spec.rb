# frozen_string_literal: true

require "rails_helper"

RSpec.describe AttendanceListsClosingJob do
  it "closes the open registers whose day is over and leaves today's open" do
    old = create(:attendance_list, start_date: 2.days.ago.change(hour: 18), end_date: 2.days.ago.end_of_day)
    today = create(:attendance_list, start_date: Time.current.beginning_of_day, end_date: Time.current.end_of_day)

    described_class.perform_now

    expect(old.reload).to be_close
    expect(today.reload).to be_open
  end
end

RSpec.describe "Reopening a closed register", type: :request do
  let(:list) { create(:attendance_list, start_date: 2.days.ago.change(hour: 18), end_date: 2.days.ago.end_of_day, status: :close) }

  it "is refused to a volunteer and allowed to an admin" do
    login_as(create(:user, :volunteer))
    patch admin_attendance_list_path(list), params: { attendance_list: { status: "open" } }
    expect(flash[:alert]).to eq(I18n.t("services.errors.reopen_needs_admin"))
    expect(list.reload).to be_close

    login_as(create(:user, :admin))
    patch admin_attendance_list_path(list), params: { attendance_list: { status: "open", name: list.name, list_type: list.list_type, start_date: list.start_date } }
    expect(list.reload).to be_open
  end
end
