# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Members::MemberHeaderComponent, type: :component do
  def render_for(person)
    render_inline(described_class.new(user: nil, person: person, current_user: create(:user, :admin)))
  end

  it "shows a single status for a person who never joined" do
    render_for(create(:person))

    expect(page).to have_text("Jamais adhéré", count: 1)
    expect(page).to have_no_text("Aucune")
  end

  it "shows the type of the running membership" do
    person = create(:person)
    create(:membership, :circus_full, person: person)

    render_for(person.reload)

    expect(page).to have_css(".membership-badge", text: "Cirque")
  end
  it "says where the person stands in two labelled facts" do
    person = create(:person)
    membership = create(:membership, :circus_full, person: person)

    render_for(person.reload)

    expect(page.all("dl dt").map(&:text)).to eq(%w[Adhésion Cotisation])
    expect(page).to have_css("dd", text: "Jusqu'au #{I18n.l(membership.ended_at)}")
    expect(page).to have_css("dd", text: "Aucune utilisable")
  end
end
