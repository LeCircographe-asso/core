# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin sidebar current page", type: :request do
  let(:admin) { create(:user, :super_admin) }

  before { login_as(admin) }

  it "marks the payments entry as the current page, and only that one" do
    get admin_payments_path

    sidebar = Nokogiri::HTML(response.body).at_css("#admin-sidebar")
    current = sidebar.css("a[aria-current='page']")
    expect(current.pluck("href")).to eq([ admin_payments_path ])
    expect(sidebar.css("details[open]")).to be_empty
  end

  it "opens only the group of the current page, even from a page reached through it" do
    get admin_duplicates_path

    sidebar = Nokogiri::HTML(response.body).at_css("#admin-sidebar")
    expect(sidebar.at_css("details[open] a[aria-current='page']")["href"]).to eq(admin_imports_path)
    expect(sidebar.css("details[open]").size).to eq(1)
  end

  it "shows a volunteer no empty group" do
    login_as(create(:user, :volunteer))
    get admin_payments_path

    groups = Nokogiri::HTML(response.body).css("#admin-sidebar details")
    # Since 2026-12-22 a volunteer reads the opening hours and the prices from the menu: two groups, one link each.
    expect(groups.map { |group| group.css("a").map { |a| a["href"] } }).to eq([ [ admin_opening_hours_path ], [ admin_hubs_memberships_path ] ])
  end
end
