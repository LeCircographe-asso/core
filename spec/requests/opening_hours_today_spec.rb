# frozen_string_literal: true

require "rails_helper"

# Le jour courant est mis en avant dans les horaires (badge « Aujourd'hui »). Il ne l'était jamais :
# le nom du jour était comparé en anglais (« tuesday ») aux clés françaises (« mardi »).
RSpec.describe "Today in the opening hours", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  it "marks today's row on the contact page" do
    travel_to Time.zone.local(2026, 12, 15, 10) do # un mardi
      get page_path("contact_us")

      today_row = Nokogiri::HTML(response.body).css("#horaires li").find { |row| row.text.include?(I18n.t("views.shared.opening_hours.today")) }
      expect(today_row&.text).to include("Mardi")
    end
  end
end
