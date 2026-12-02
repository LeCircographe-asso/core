# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin attendance lists", type: :request do
  before { login_as(create(:user, :admin)) }

  it "filters by Paris month, first hour and last evening included" do
    create(:attendance_list, name: "Avant", start_date: "2026-11-30 23:30", end_date: "2026-11-30 23:59")
    create(:attendance_list, name: "Premier matin", start_date: "2026-12-01 00:30", end_date: "2026-12-01 23:59")
    create(:attendance_list, name: "Dernier soir", start_date: "2026-12-31 23:30", end_date: "2026-12-31 23:59")
    create(:attendance_list, name: "Apres", start_date: "2027-01-01 00:30", end_date: "2027-01-01 23:59")

    get admin_attendance_lists_path(month: "2026-12")

    expect(response.body).to include("Premier matin", "Dernier soir")
    expect(response.body).not_to include("Avant")
    expect(response.body).not_to include("Apres")
  end
end
