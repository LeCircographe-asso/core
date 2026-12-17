# frozen_string_literal: true

require "rails_helper"

RSpec.describe JournalEntry do
  let(:actor) { create(:user, :admin) }
  let(:person) { create(:person) }

  describe "recording instrumented events" do
    it "records a listed event with its author, person and details" do
      ActiveSupport::Notifications.instrument("member_number.changed",
                                              person_id: person.id, old_number: "26C001", new_number: "26C002", changed_by_id: actor.id)

      entry = described_class.last
      expect(entry).to have_attributes(event: "member_number.changed", audience: "admin", actor: actor, person: person)
      expect(entry.data).to eq("old_number" => "26C001", "new_number" => "26C002")
    end

    it "keeps account actions for super admins" do
      ActiveSupport::Notifications.instrument("user.role_changed", user_id: 1, person_id: person.id, changed_by_id: actor.id,
                                                                   from: "volunteer", to: "admin")

      expect(described_class.last.audience).to eq("super_admin")
    end

    it "keeps staff invitations and leaves out the ones sent by a public sign-up" do
      ActiveSupport::Notifications.instrument("account.invitation_sent", person_id: person.id, invited_by_id: nil)
      expect(described_class.count).to eq(0)

      ActiveSupport::Notifications.instrument("account.invitation_sent", person_id: person.id, invited_by_id: actor.id)
      expect(described_class.last).to have_attributes(event: "account.invitation_sent", actor: actor, person: person)
    end

    it "ignores events that are not listed" do
      expect { ActiveSupport::Notifications.instrument("attendance.created", person_id: person.id) }
        .not_to change(described_class, :count)
    end

    it "never stores secrets or records, at any depth" do
      ActiveSupport::Notifications.instrument("user.updated", user_id: 1, person_id: person.id, updated_by_id: actor.id,
                                                              changes: { "password_digest" => %w[a b], "first_name" => %w[Ana Anna] },
                                                              person: person)

      expect(described_class.last.data).to eq("user_id" => 1, "changes" => { "first_name" => %w[Ana Anna] })
    end

    it "falls back on the signed-in user when the event names no author" do
      allow(Current).to receive(:user).and_return(actor)

      ActiveSupport::Notifications.instrument("export.admin", export: "payments", rows: 3)

      expect(described_class.last.actor).to eq(actor)
    end

    it "never makes the traced action fail" do
      allow(described_class).to receive(:create!).and_raise(ActiveRecord::StatementInvalid, "locked")

      expect { ActiveSupport::Notifications.instrument("payment.updated", person_id: person.id) }.not_to raise_error
    end
  end

  describe ".purge_expired" do
    it "deletes entries older than two years only" do
      old = described_class.create!(event: "payment.created", created_at: 25.months.ago)
      kept = described_class.create!(event: "payment.created", created_at: 23.months.ago)

      described_class.purge_expired

      expect(described_class.where(id: [ old.id, kept.id ])).to contain_exactly(kept)
    end
  end
end
