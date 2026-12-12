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
