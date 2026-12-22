# frozen_string_literal: true

require "rails_helper"

# Decision of 2026-12-23: the figures above the member list are its quick filters.
RSpec.describe "Member list quick filters", type: :request do
  before do
    login_as(create(:user, :admin))
    create(:membership, :active, :current, membership_type: create(:membership_type, :circus))
    create(:person)
  end

  def pills
    Nokogiri::HTML(response.body).css("nav [data-stat-type]")
  end

  it "shows each figure as a link that filters the list, the one in use marked" do
    get admin_members_path(filter: "with_active_membership")

    current = pills.find { |pill| pill["data-stat-type"] == "with_active_membership" }
    expect(current["href"]).to include("filter=with_active_membership")
    expect(current["aria-current"]).to eq("true")
    expect(current.text.squish).to eq("Adhérents 1")
    expect(pills.count { |pill| pill["aria-current"] }).to eq(1)
  end

  it "keeps the figures of the whole base while a filter is in use" do
    get admin_members_path
    unfiltered = pills.map { |pill| pill.text.squish }

    get admin_members_path(filter: "with_active_membership")

    expect(pills.map { |pill| pill.text.squish }).to eq(unfiltered)
  end
end
