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

  it "explains in plain text what a person without membership or email cannot do yet" do
    render_for(create(:person, email: nil))

    expect(page).to have_css("li", text: note(:contribution_needs_circus))
    expect(page).to have_css("li", text: note(:invitation_needs_email))
    expect(page).to have_no_button(note(:invite_account))
  end

  it "offers the contribution and the invitation to a Circus member with an email" do
    render_for(create(:person, :with_circus_membership, email: "membre@example.com"))

    expect(page).to have_link(note(:buy_contribution))
    expect(page).to have_button(note(:invite_account))
    expect(page).to have_no_css("li")
  end

  it "opens the membership tab, where active contributions are listed" do
    person = create(:person, :with_circus_membership)
    create(:contribution, person: person)

    render_for(person.reload)

    expect(page).to have_css("a[href$='#membership']")
  end

  context "when the membership ends within 30 days" do
    let(:person) { create(:person) }

    def ending_soon(trait)
      create(:membership, :active, person: person, membership_type: create(:membership_type, trait),
                                   started_at: 11.months.ago, ended_at: 10.days.from_now)
    end

    it "offers a Basic member to renew or to move to Circus" do
      ending_soon(:basic)
      render_for(person)

      expect(page).to have_link(note(:renew_membership))
      expect(page).to have_link(note(:upgrade_to_circus))
    end

    it "stops offering the renewal once it is sold" do
      current = ending_soon(:circus)
      create(:membership, :active, person: person, membership_type: current.membership_type,
                                   started_at: current.ended_at + 1.day, ended_at: current.ended_at + 1.year)
      render_for(person)

      expect(page).to have_no_link(note(:renew_membership))
    end
  end
end
