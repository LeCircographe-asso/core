# frozen_string_literal: true

require "rails_helper"

# Decision of 2026-12-22: the team works behind the maintenance page; the public only sees that page.
RSpec.describe "Team access during maintenance", type: :request do
  around do |example|
    original = ENV.fetch("MAINTENANCE_MODE", nil)
    ENV["MAINTENANCE_MODE"] = "true"
    example.run
  ensure
    original.nil? ? ENV.delete("MAINTENANCE_MODE") : ENV["MAINTENANCE_MODE"] = original
  end

  # A real sign-in, for the cookie the maintenance layer reads; the application side of request specs
  # resumes the session through the project's stub (spec/support/authentication_helpers.rb).
  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: user.password }
    @current_session = user.sessions.last
  end

  it "shows the maintenance page to a visitor, with the team's door" do
    get root_path

    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).to include(new_session_path)

    get new_session_path
    expect(response).to have_http_status(:ok)
  end

  it "lets a signed-in volunteer and admin use the site and the back office" do
    %i[volunteer admin].each do |role|
      sign_in(create(:user, role))

      get admin_dashboard_index_path
      expect(response).to have_http_status(:ok)
      get root_path
      expect(response).to have_http_status(:ok)

      reset!
      @current_session = nil
    end
  end

  it "keeps a signed-in member on the maintenance page" do
    sign_in(create(:user))

    get root_path
    expect(response).to have_http_status(:service_unavailable)
    get user_path
    expect(response).to have_http_status(:service_unavailable)
  end

  it "keeps a closed team account out" do
    admin = create(:user, :admin)
    sign_in(admin)
    admin.update!(deleted: true, deleted_at: Time.current)

    get admin_dashboard_index_path
    expect(response).to have_http_status(:service_unavailable)
  end
end
