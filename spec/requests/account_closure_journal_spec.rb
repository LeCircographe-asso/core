# frozen_string_literal: true

require "rails_helper"

# Issue 815: who closed an account, and why, must be found again in the journal.
RSpec.describe "Journal of closed accounts", type: :request do
  it "records the member who closes their own account" do
    member = create(:user)
    login_as(member)

    expect { delete user_path }.to change { JournalEntry.where(event: "user.account_closed").count }.by(1)

    expect(member.reload).to be_deleted
    expect(JournalEntry.where(event: "user.account_closed").last.actor).to eq(member)
  end

  it "records the admin and the reason when a record is archived from the admin" do
    admin = create(:user, :super_admin)
    person = create(:person)
    login_as(admin)

    expect { delete admin_member_path(person) }.to change { JournalEntry.where(event: "person.archived").count }.by(1)

    entry = JournalEntry.where(event: "person.archived").last
    expect(entry.actor).to eq(admin)
    expect(entry.data["reason"]).to be_present
  end
end
