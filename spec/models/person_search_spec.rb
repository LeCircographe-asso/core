# frozen_string_literal: true

require "rails_helper"

# The one rule to find a person in the back office (decision of 2026-12-23).
RSpec.describe "Finding a person", type: :model do
  let!(:ondine) do
    create(:person, first_name: "Ondine", last_name: "Trapèze", email: "ondine_t@example.test", phone: "06 12 34 56 78")
  end
  let!(:basile) { create(:person, first_name: "Basile", last_name: "Monocycle", email: "basile@example.test", phone: "+33 7 11 22 33 44") }

  def found(query) = Person.search_by_contact(query).to_a

  it "finds by name in any order, without accents or capitals" do
    expect(found("trapeze ond")).to eq([ ondine ])
  end

  it "finds by a piece of email, from three characters, and treats _ and % as plain characters" do
    expect(found("ondine_t@")).to eq([ ondine ])
    expect(found("ondine%")).to be_empty
    expect(found("ex")).to be_empty
  end

  it "finds by phone however it is typed or stored" do
    expect(found("0612345678")).to eq([ ondine ])
    expect(found("06.12.34")).to eq([ ondine ])
    expect(found("07 11 22 33 44")).to eq([ basile ])
    expect(found("+33612345678")).to eq([ ondine ])
  end

  it "gives the front desk and the registers the same rule" do
    expect(PersonNameSearch.call(query: "06 12 34 56 78")).to eq([ ondine ])
    expect(PersonNameSearch.call(query: "basile@example")).to eq([ basile ])
  end
end
