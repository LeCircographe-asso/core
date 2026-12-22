# frozen_string_literal: true

require "rails_helper"

# Typing in a search field reloads the results only: each list sits in a turbo-frame that its form
# targets, and the field stays outside of it (it used to be redrawn while typing).
RSpec.describe "Search results reload without the field", type: :request do
  before { login_as(create(:user, :admin)) }

  {
    "members" => [ -> { admin_members_path }, "members_results" ],
    "payments" => [ -> { admin_payments_path }, "payments_results" ],
    "attendances" => [ -> { admin_attendances_path }, "attendances_results" ],
    "add to a register" => [ -> { new_admin_attendance_path }, "attendance_people" ],
    "roles" => [ -> { admin_roles_path }, "roles_results" ]
  }.each do |name, (path, frame)|
    it "#{name}: the form targets the results frame and the field is outside it" do
      get instance_exec(&path)

      page = Nokogiri::HTML(response.body)
      form = page.at_css(%(form[data-turbo-frame="#{frame}"]))
      expect(form).to be_present
      expect(page.at_css("turbo-frame##{frame}")["target"]).to eq("_top")
      expect(page.css("turbo-frame##{frame} input[type=search], turbo-frame##{frame} input#search")).to be_empty
    end
  end
end
