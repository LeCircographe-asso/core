# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Deleting stored data from the back office", type: :request do
  let(:super_admin) { create(:user, :super_admin) }
  let(:admin) { create(:user, :admin) }
  let!(:message) { ContactMessage.create!(name: "Jane", email: "jane@example.com", category: "technical", body: "Bonjour") }
  let!(:bug_report) { create(:bug_report) }
  let!(:run) do
    ImportRun.create!(user: admin, filename: "membres.csv",
                      file: { io: StringIO.new("a;b\n"), filename: "membres.csv", content_type: "text/csv" })
  end

  it "lets a super admin delete a message, a bug report and an import file, each with a journal entry" do
    login_as(super_admin)

    get admin_contact_message_path(message)
    expect(response.body).to include(I18n.t("admin.stored_data.delete"))

    expect do
      delete admin_contact_message_path(message)
      delete admin_bug_report_path(bug_report)
      delete file_admin_import_run_path(run)
    end.to change { JournalEntry.where(event: "stored_data.deleted", actor: super_admin).count }.by(3)

    expect(ContactMessage.exists?(message.id)).to be(false)
    expect(BugReport.exists?(bug_report.id)).to be(false)
    expect(run.reload.file).not_to be_attached

    get admin_journal_entries_path
    expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.journal_entries.index.events.stored_data_deleted"))
  end

  it "refuses an admin, and shows no button" do
    login_as(admin)

    get admin_contact_message_path(message)
    expect(response.body).not_to include(I18n.t("admin.stored_data.delete"))

    delete admin_contact_message_path(message)
    delete admin_bug_report_path(bug_report)
    delete file_admin_import_run_path(run)

    expect(ContactMessage.exists?(message.id)).to be(true)
    expect(BugReport.exists?(bug_report.id)).to be(true)
    expect(run.reload.file).to be_attached
  end
end
