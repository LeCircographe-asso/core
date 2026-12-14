# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin sidebar current page", type: :request do
  let(:admin) { create(:user, :super_admin) }

  before { login_as(admin) }

  it "marks the payments entry as the current page, and only that one" do
    get admin_payments_path

    sidebar = Nokogiri::HTML(response.body).at_css("#admin-sidebar")
    current = sidebar.css("a[aria-current='page']")
    expect(current.map { |link| link["href"] }).to eq([ admin_payments_path ])
  end
end
