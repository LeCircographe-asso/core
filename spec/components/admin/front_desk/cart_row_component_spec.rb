# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::FrontDesk::CartRowComponent, type: :component do
  let(:basic) { create(:membership_type, :basic) }
  let(:circus) { create(:membership_type, :circus) }
  let(:person) { create(:person) }

  before do
    basic
    circus
  end

  # Visible text (apostrophes and accents unescaped).
  def render_row
    render_inline(described_class.new(person: person)).text
  end

  it "offers a new membership to someone without one" do
    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.kinds.new"))
  end

  it "offers the Circus upgrade to a Basic member" do
    create(:membership, :active, :current, person: person, membership_type: basic)

    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.kinds.upgrade"))
  end

  it "offers a renewal from the day after the current end when it expires soon" do
    current = create(:membership, :active, person: person, membership_type: circus, started_at: 11.months.ago, ended_at: 10.days.from_now)

    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.kinds.renewal", date: I18n.l(current.ended_at + 1.day)))
  end

  it "offers no membership when the ongoing one covers the person" do
    create(:membership, :active, :current, person: person, membership_type: circus)

    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.membership_covered"))
  end

  it "offers no contribution formula while one is active (upgrade happens on the member page)" do
    create(:membership, :active, :current, person: person, membership_type: circus)
    create(:contribution, :active, person: person, sessions_remaining: 5)

    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.contribution_active"))
    expect(rendered_content).not_to include("[contribution_formula_id]")
  end

  it "replaces the check-in box when the person is already checked in today" do
    create(:attendance, person: person, date: Date.current)

    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.already_present"))
    expect(rendered_content).not_to include("[check_in]")
  end
end
