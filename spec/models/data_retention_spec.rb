# frozen_string_literal: true

require "rails_helper"

# Decision of 2026-12-22: a year for everything that is finished, and a super admin may delete by hand.
RSpec.describe DataRetention do
  include ActiveSupport::Testing::TimeHelpers

  let(:admin) { create(:user, :admin) }

  def message(handled_at: nil)
    ContactMessage.create!(name: "Jane", email: "jane@example.com", category: "technical", body: "Bonjour").tap do |record|
      record.update!(status: :handled, handled_at:, handled_by_user: admin) if handled_at
    end
  end

  def import_run(created_at:)
    ImportRun.create!(user: admin, filename: "membres.csv", created_at:,
                      file: { io: StringIO.new("a;b\n"), filename: "membres.csv", content_type: "text/csv" })
  end

  describe ".purge_expired!" do
    it "erases handled messages, closed bug reports and import files once a year old, and nothing else" do
      old_message = message(handled_at: 13.months.ago)
      recent_message = message(handled_at: 11.months.ago)
      unanswered = travel_to(2.years.ago) { message }
      old_closed = create(:bug_report, status: :resolved, created_at: 13.months.ago)
      old_open = create(:bug_report, status: :new_report, created_at: 13.months.ago)
      old_run = import_run(created_at: 13.months.ago)
      recent_run = import_run(created_at: 1.month.ago)

      counts = described_class.purge_expired!

      expect(counts).to eq(contact_messages: 1, bug_reports: 1, import_files: 1)
      expect(ContactMessage.all).to contain_exactly(recent_message, unanswered)
      expect(ContactMessage.exists?(old_message.id)).to be(false)
      expect(BugReport.all).to contain_exactly(old_open)
      expect(BugReport.exists?(old_closed.id)).to be(false)
      expect(old_run.reload.file).not_to be_attached
      expect(old_run.filename).to eq("membres.csv")
      expect(recent_run.reload.file).to be_attached
    end

    it "keeps a room request whose message goes" do
      old_message = message(handled_at: 13.months.ago)
      booking = create(:room_booking, contact_message: old_message)

      described_class.purge_expired!

      expect(booking.reload.contact_message_id).to be_nil
    end

    it "writes one journal entry for the night, and none when nothing went" do
      expect { described_class.purge_expired! }.not_to change(JournalEntry, :count)

      message(handled_at: 13.months.ago)
      expect { described_class.purge_expired! }.to change { JournalEntry.where(event: "stored_data.purged").count }.by(1)
    end
  end
end
