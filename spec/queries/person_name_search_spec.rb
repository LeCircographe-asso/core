# frozen_string_literal: true

require "rails_helper"

RSpec.describe PersonNameSearch do
  describe ".call" do
    it "finds people whose first or last name matches the query" do
      match = create(:person, first_name: "Camille", last_name: "Durand")
      create(:person, first_name: "Someone", last_name: "Else")

      expect(described_class.call(query: "Camille")).to include(match)
    end

    it "matches on last_name too" do
      match = create(:person, first_name: "Jean", last_name: "Camille")

      expect(described_class.call(query: "Camille")).to include(match)
    end

    it "matches first and last name together, in any order" do
      match = create(:person, first_name: "Léa", last_name: "Martin-Dupont")
      create(:person, first_name: "Léa", last_name: "Bernard")

      [ "Léa Martin", "martin lea", "LEA MARTIN DUPONT", "Léa Martin-D" ].each do |query|
        expect(described_class.call(query: query)).to contain_exactly(match)
      end
    end

    it "ignores accents both ways" do
      accented = create(:person, first_name: "Zoé", last_name: "Façade")
      plain = create(:person, first_name: "Zoe", last_name: "Facade")

      expect(described_class.call(query: "zoe facade")).to contain_exactly(accented, plain)
      expect(described_class.call(query: "Zoé Façade")).to contain_exactly(accented, plain)
    end

    it "matches the member number" do
      match = create(:person, member_number: "26C042")

      expect(described_class.call(query: "26c042")).to contain_exactly(match)
    end

    it "treats wildcards as plain characters" do
      create(:person, first_name: "Camille")

      expect(described_class.call(query: "C*e")).to be_empty
      expect(described_class.call(query: "[a-z]")).to be_empty
    end

    it "excludes the given ids" do
      match = create(:person, first_name: "Camille")

      expect(described_class.call(query: "Camille", exclude_ids: [ match.id ])).to be_empty
    end

    it "returns none for a query shorter than the minimum length" do
      create(:person, first_name: "A")

      expect(described_class.call(query: "a")).to be_empty
    end

    it "returns none for a blank query" do
      expect(described_class.call(query: nil)).to be_empty
    end

    it "respects the limit" do
      3.times { |n| create(:person, first_name: "Camille#{n}") }

      expect(described_class.call(query: "Camille", limit: 2).count).to eq(2)
    end
  end
end
