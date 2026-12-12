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
end
