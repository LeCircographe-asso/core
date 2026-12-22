# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Members::MemberActionsComponent, type: :component do
  let(:admin) { create(:user, :admin) }

  def render_for(person)
    render_inline(described_class.new(person: person, current_user: admin))
  end

  def note(key)
    I18n.t("admin.members.member_actions.#{key}")
  end

  it "offers the deletion to an admin only: a volunteer would be refused by the server" do
    person = create(:user).person

    render_inline(described_class.new(person: person, current_user: create(:user, :volunteer)))
    expect(page).to have_no_button(note(:delete))

    render_for(person)
    expect(page).to have_button(note(:delete))
  end

  it "explains in plain text why someone without email cannot be invited yet" do
    render_for(create(:person, email: nil))

    expect(page).to have_css("li", text: note(:invitation_needs_email))
    expect(page).to have_no_button(note(:invite_account))
  end

  it "sells through the front desk only, and offers the invitation when there is an email" do
    person = create(:person, :with_circus_membership, email: "membre@example.com")
    render_for(person)

    expect(page).to have_link(I18n.t("admin.front_desks.show.checkout_member"), href: "/admin/front_desk?person_id=#{person.id}")
    expect(page).to have_button(note(:invite_account))
    expect(page).to have_no_css("li", text: note(:invitation_needs_email))
  end

  it "opens the membership tab, where active contributions are listed" do
    person = create(:person, :with_circus_membership)
    create(:contribution, person: person)

    render_for(person.reload)

    expect(page).to have_css("a[href$='#membership']")
  end

  describe "one-tap attendance" do
    let(:circus_member) { create(:person, :with_circus_membership) }

    def sell(formula, **attributes)
      create(:contribution, person: circus_member, contribution_formula: create(:contribution_formula, formula), **attributes)
    end

    it "asks for a confirmation only when a session is used" do
      sell(:annual)
      render_for(circus_member)
      expect(page).to have_button(note(:mark_present))
      expect(page).to have_no_css("form[action$='/attendances'][data-turbo-confirm]")

      circus_member.contributions.destroy_all
      sell(:pack10, sessions_remaining: 5)
      render_for(circus_member.reload)
      expect(page).to have_css("form[action$='/attendances'][data-turbo-confirm='#{I18n.t("admin.members.member_actions.mark_present_confirm", count: 4)}']")
    end

    it "is there for a Basic visitor, not without a membership" do
      render_for(create(:person, :with_basic_membership))
      expect(page).to have_button(note(:mark_present))

      render_for(create(:person))
      expect(page).to have_no_button(note(:mark_present))
      expect(page).to have_no_css("li", text: note(:no_usable_contribution))
    end

    it "points to the front desk when there is no usable contribution" do
      render_for(circus_member)

      expect(page).to have_no_button(note(:mark_present))
      expect(page).to have_css("li", text: note(:no_usable_contribution))
    end

    it "disappears once the person is checked in" do
      sell(:annual)
      FrontDesk::TrainingVisit.new.check_in(circus_member)
      render_for(circus_member.reload)

      expect(page).to have_no_button(note(:mark_present))
      expect(page).to have_no_css("li", text: note(:no_usable_contribution))
    end
  end

  context "when the membership ends within 30 days" do
    let(:person) { create(:person) }

    let(:circus) { create(:membership_type, :circus) }
    let!(:current) do
      create(:membership, :active, person: person, membership_type: circus, started_at: 11.months.ago, ended_at: 10.days.from_now)
    end
    let(:reminder) { I18n.t("admin.members.member_actions.renewal_due", date: I18n.l(current.ended_at)) }

    it "says so, until the next one is sold" do
      render_for(person)
      expect(page).to have_css("li", text: reminder)

      create(:membership, :active, person: person, membership_type: circus,
                                   started_at: current.ended_at + 1.day, ended_at: current.ended_at + 1.year)
      render_for(person)
      expect(page).to have_no_css("li", text: reminder)
    end
  end
end
