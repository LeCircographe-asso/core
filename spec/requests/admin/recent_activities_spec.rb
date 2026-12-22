# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::RecentActivities", type: :request do
  let(:frame) { { "Turbo-Frame" => "recent-activity" } }

  it "gives each person their own list" do
    create(:room_booking, project_name: "Cie Secrète")
    allow(FeatureFlag).to receive(:enabled?).and_call_original
    allow(FeatureFlag).to receive(:enabled?).with(:room_booking).and_return(true)

    login_as(create(:user, :admin))
    get admin_recent_activity_path, headers: frame
    expect(response.parsed_body.at_css("turbo-frame#recent-activity").text).to include("Cie Secrète")

    logout
    login_as(create(:user, :volunteer))
    get admin_recent_activity_path, headers: frame
    expect(response.parsed_body.at_css("turbo-frame#recent-activity")).to be_present
    expect(response.body).not_to include("Cie Secrète")
  end

  # With a src in the page, Turbo would load the panel again as soon as the dashboard opens.
  it "gives the panel its address without a src" do
    login_as(create(:user, :admin))
    get admin_dashboard_index_path

    panel = response.parsed_body.at_css("turbo-frame#recent-activity")
    expect(panel["src"]).to be_nil
    expect(panel["data-src"]).to eq(admin_recent_activity_path)
  end

  it "is closed to a member without a staff role" do
    login_as(create(:user))
    get admin_recent_activity_path, headers: frame
    expect(response).to redirect_to(root_path)
  end

  it "opens the dashboard when visited outside the panel" do
    login_as(create(:user, :admin))
    get admin_recent_activity_path
    expect(response).to redirect_to(admin_dashboard_index_path)
  end

  it "does not keep an unattended session open" do
    login_as(create(:user, :admin))
    @current_session.update!(updated_at: 10.minutes.ago)

    expect { get admin_recent_activity_path, headers: frame }.not_to(change { @current_session.reload.updated_at })
    expect(response).to have_http_status(:ok)

    @current_session.update!(updated_at: 16.minutes.ago)
    get admin_recent_activity_path, headers: frame
    expect(response).to redirect_to(new_session_path)
  end
end
