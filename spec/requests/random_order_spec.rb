# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Order of the board and the partners on the website", type: :request do
  def orders(names)
    Array.new(8) do
      get page_path("about")
      names.sort_by { |name| response.body.index(name) }
    end
  end

  it "changes from one visit to the next and shows everyone" do
    board = Array.new(7) { |i| create(:board_member, name: "Personne du CA #{i}").name }
    partners = Array.new(7) { |i| create(:partner, name: "Structure amie #{i}").name }

    [ board, partners ].each { |names| expect(orders(names).uniq.size).to be > 1 }
  end
end
