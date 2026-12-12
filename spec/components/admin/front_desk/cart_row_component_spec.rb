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

  it "replaces the check-in box when the person is already checked in today" do
    create(:attendance, person: person, date: Date.current)

    expect(render_row).to include(I18n.t("admin.front_desk.cart_row.already_present"))
    expect(rendered_content).not_to include("[check_in]")
  end

  context "with formulas" do
    let!(:pack10) { create(:contribution_formula, :pack10, membership_type: circus) }
    let!(:annual) { create(:contribution_formula, :annual, membership_type: circus) }

    def row(for_person = person)
      render_inline(described_class.new(person: Person.find(for_person.id)))
    end

    def values(page, field)
      page.css("[name='checkout[items][#{person.id}][#{field}]']").pluck("value").compact_blank.map(&:to_i)
    end

    it "proposes both rates, and asks for the reason only when it is not known yet" do
      reduced = create(:membership_type, :circus, rate_kind: "reduced")

      expect(values(row, :membership_type_id)).to include(reduced.id)
      expect(row.css("[name$='[reduced_rate_reason]']")).not_to be_empty

      person.update!(reduced_rate_eligible: true, reduced_rate_reason: "RSA")
      expect(row.css("[name$='[reduced_rate_reason]']")).to be_empty
    end

    it "proposes only the formulas a running pack can change to" do
      create(:membership, :active, :current, person: person, membership_type: circus)
      expect(values(row, :contribution_formula_id)).to contain_exactly(pack10.id, annual.id)

      create(:contribution, :active, :with_sessions, person: person, contribution_formula: pack10)
      expect(values(row, :contribution_formula_id)).to eq([ annual.id ])
    end

    it "proposes other people's packs to someone without a contribution" do
      create(:membership, :active, :current, person: person, membership_type: circus)
      pack = create(:contribution, :active, :with_sessions, contribution_formula: pack10)
      create(:contribution, contribution_formula: pack10, status: :suspended, sessions_remaining: 5)

      expect(row.css("[name$='[lent_contribution_id]'] option").pluck("value").compact_blank).to eq([ pack.id.to_s ])

      create(:contribution, :active, :with_sessions, person: person, contribution_formula: pack10)
      expect(row.css("[name$='[lent_contribution_id]']")).to be_empty
    end
  end
end
