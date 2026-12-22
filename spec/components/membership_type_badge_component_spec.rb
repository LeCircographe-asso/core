# frozen_string_literal: true

require "rails_helper"

RSpec.describe MembershipTypeBadgeComponent, type: :component do
  it "shows the simplified type name for an active membership" do
    person = create(:person)
    create(:membership, :circus_full, person: person)

    render_inline(described_class.new(person: person))

    expect(rendered_content).to include("Cirque")
  end

  it "says Adhérent, with the category when it is not the base one", :aggregate_failures do
    circus, basic = create(:person), create(:person)
    create(:membership, membership_type: create(:membership_type, :circus), person: circus)
    create(:membership, membership_type: create(:membership_type, :basic), person: basic)

    render_inline(described_class.new(person: circus))
    expect(page).to have_css("span.bg-purple-100", text: "Adhérent Cirque")

    render_inline(described_class.new(person: basic))
    expect(page).to have_css("span.bg-blue-100", text: /\A\s*Adhérent\s*\z/)
  end

  it "shows 'Aucune' when the person has no active membership" do
    person = create(:person)

    render_inline(described_class.new(person: person))

    expect(rendered_content).to include("Aucune")
  end
end
