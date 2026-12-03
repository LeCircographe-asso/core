# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Attendance button on the member page", type: :request do
  before { login_as(create(:user, :admin)) }

  def button?(person)
    get admin_member_path(person)
    expect(response).to have_http_status(:success)
    response.body.include?(new_admin_member_attendance_path(person))
  end

  it "is shown to Circus members and Basic visitors, not without a membership" do
    expect(button?(create(:person, :with_circus_membership))).to be(true)
    expect(button?(create(:person, :with_basic_membership))).to be(true)
    expect(button?(create(:person))).to be(false)
  end
end
