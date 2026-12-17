# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::HealthReports", type: :request do
  it "is a super admin tool" do
    login_as(create(:user, :admin))

    get admin_health_reports_path
    expect(response).to redirect_to(admin_dashboard_index_path)
  end

  it "says when every check passes" do
    login_as(create(:user, :super_admin))

    get admin_health_reports_path
    expect(Nokogiri::HTML5(response.body).at_css("main [role='status'], [role='status']").text).to include("Tout va bien")
  end

  it "puts the failing checks first, with a link to each item" do
    recorder = create(:user, :super_admin)
    login_as(recorder)
    empty = create(:payment, person: create(:person), recorded_by: recorder, total_cents: 1_000)
    wrong = create(:payment, person: create(:person), recorded_by: recorder, total_cents: 2_000)
    create(:payment_line, payment: wrong, item: create(:membership_type), item_type: "MembershipType", amount_cents: 1_500)
    day = create(:contribution, person: create(:person, :with_active_membership), contribution_formula: create(:contribution_formula, :day))
    day.update_columns(sessions_remaining: 2) # rubocop:disable Rails/SkipsModelValidations

    get admin_health_reports_path

    page = Nokogiri::HTML5(response.body)
    expect(page.css("[id^='check_']").first(3).pluck("id"))
      .to eq(%w[check_payments_without_lines check_payments_with_mismatched_totals check_contribution_invariant_issues])
    expect(page.at_css("#check_payments_without_lines a")["href"]).to eq(admin_payment_path(empty))
    expect(page.at_css("#check_payments_with_mismatched_totals a").text).to include("20 €", "15 €")
    expect(page.at_css("#check_contribution_invariant_issues a")["href"]).to eq(admin_member_path(day.person))
  end
end
