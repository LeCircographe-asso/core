# frozen_string_literal: true

# What the site forgets by itself after a year (decision of 2026-12-22), and the deletion a super
# admin can ask for from the back office. Only what is finished goes: an unanswered message or an
# open bug report stays, however old.
#
# - contact messages: handled, a year after they were handled;
# - bug reports: closed (resolved or "won't fix"), a year after they were last seen;
# - import files: the uploaded file of a run a year old. The run and its rows stay as the trace.
module DataRetention
  PERIOD = 1.year
  KINDS = %w[contact_message bug_report import_file].freeze

  module_function

  def expired_contact_messages
    ContactMessage.handled.where(handled_at: ...PERIOD.ago)
  end

  def expired_bug_reports
    BugReport.where(status: %i[resolved wont_fix])
             .where("COALESCE(bug_reports.last_occurred_at, bug_reports.created_at) < ?", PERIOD.ago)
  end

  def expired_import_files
    ImportRun.where(created_at: ...PERIOD.ago).joins(:file_attachment)
  end

  # Nightly (RetentionPurgeJob). One journal entry for the night, none when nothing went.
  def purge_expired!
    counts = {
      contact_messages: expired_contact_messages.destroy_all.size,
      bug_reports: expired_bug_reports.destroy_all.size,
      import_files: expired_import_files.each { |run| run.file.purge }.size
    }
    ActiveSupport::Notifications.instrument("stored_data.purged", **counts) if counts.values.sum.positive?
    counts
  end

  # Asked by a super admin, whatever the age. `record`: a ContactMessage, a BugReport, or an ImportRun
  # (its file only).
  def delete!(record, by:)
    kind = record.is_a?(ImportRun) ? "import_file" : record.model_name.singular
    raise ArgumentError, "nothing to delete for #{kind}" unless KINDS.include?(kind)

    kind == "import_file" ? record.file.purge : record.destroy!
    ActiveSupport::Notifications.instrument("stored_data.deleted", kind: kind, record_id: record.id, deleted_by_id: by.id)
  end
end
