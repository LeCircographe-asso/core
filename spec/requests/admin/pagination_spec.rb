# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin pagination", type: :request do
  before do
    login_as(create(:user, :admin))
    create_list(:person, 25, last_name: "Trapeze")
  end

  def page_links
    Nokogiri::HTML(response.body).css("nav[aria-label='#{I18n.t('admin.pagination.label')}'] a").pluck("href")
  end

  it "shows the current page and keeps the filters and the page size in the links" do
    get admin_members_path(search: "Trapeze", items: 10, page: 2)

    current = Nokogiri::HTML(response.body).at_css("nav [aria-current=page]:not(.truncate)")
    expect(current.text).to eq("2")
    expect(page_links).to be_present
    expect(page_links).to all(include("search=Trapeze").and(include("items=10")))
  end

  it "keeps the filters when the page size changes, and goes back to the first page" do
    get admin_members_path(search: "Trapeze", page: 2)

    form = Nokogiri::HTML(response.body).at_css("form:has(select[name=items])")
    expect(form.at_css("input[name=search]")["value"]).to eq("Trapeze")
    expect(form.at_css("input[name=page]")).to be_nil
  end

  it "shows nothing when everything fits on one page" do
    get admin_contact_messages_path

    expect(page_links).to be_empty
  end

  it "falls back to 15 rows for a page size it does not offer" do
    get admin_members_path(search: "Trapeze", items: 0)

    expect(Nokogiri::HTML(response.body).at_css("select[name=items] option[selected]")["value"]).to eq("15")
  end
end
