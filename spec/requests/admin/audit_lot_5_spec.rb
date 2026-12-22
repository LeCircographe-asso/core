# frozen_string_literal: true

require "rails_helper"

# Small fixes from the audit of 2026-12-21 (issue #895), one example each.
RSpec.describe "Audit fixes, lot 5", type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  it "keeps who ticked a person in" do
    person = create(:person, :with_circus_membership)
    Current.session = admin.sessions.last

    result = Attendances::Creator.new(person_id: person.id, attendance_list_id: create(:attendance_list).id).call

    expect(result.attendance.recorded_by).to eq(admin)
  end

  it "shows a pack set aside on the member page" do
    person = create(:person, :with_circus_membership)
    pack = create(:contribution, person:, sessions_remaining: 4)
    pack.suspend!(reason: "upgrade")

    get admin_member_path(person)

    expect(CGI.unescapeHTML(response.body)).to include(
      I18n.t("admin.members.membership_display.pack_set_aside", name: pack.contribution_formula.name, count: 4)
    )
  end

  it "does not promise back a pack whose payment was cancelled" do
    person = create(:person, :with_circus_membership)
    pack = create(:contribution, person:, sessions_remaining: 4)
    payment = create(:payment, person:, status: :cancel)
    create(:payment_line, payment:, item: pack, person:)
    pack.suspend!(reason: "payment cancelled")

    get admin_member_path(person)

    expect(CGI.unescapeHTML(response.body)).not_to include(
      I18n.t("admin.members.membership_display.pack_set_aside", name: pack.contribution_formula.name, count: 4)
    )
  end
end
