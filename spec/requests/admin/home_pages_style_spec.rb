# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin dashboard and front desk", type: :request do
  def page = Nokogiri::HTML(response.body)

  it "opens the dashboard on the shared banner, with its figures" do
    membership = create(:membership, :active, :current, membership_type: create(:membership_type, :circus))
    login_as(create(:user, :volunteer))
    get admin_dashboard_index_path

    expect(page.css("h1").map { |h1| h1.text.squish }).to eq([ "Tableau de bord" ])
    expect(page.css("header.admin-page-header a").pluck("href")).to eq([ admin_front_desk_path, new_admin_member_path ])
    figures = page.css("#dashboard-stats-bar dl > div").map { |card| card.css("dt, dd").map { |node| node.text.squish } }
    expect(figures.size).to eq(5)
    expect(figures.first).to eq([ "Adhésions en cours", "1", "#{membership.membership_type.category_humanized} 1" ])
    expect(response.body).not_to match(/translation missing/i)
  end

  it "shows each price of the front desk next to its choice" do
    formula = create(:contribution_formula, :pack10, membership_type: create(:membership_type, :circus), price_cents: 3000)
    login_as(create(:user, :volunteer))
    get admin_front_desk_person_path(create(:person))

    choice = page.at_css("input[name$='[contribution_formula_id]'][value='#{formula.id}']").ancestors("label").first
    expect(choice.css("> span").map { |node| node.text.squish }).to eq([ formula.name, "30,00 €" ])
  end
end
