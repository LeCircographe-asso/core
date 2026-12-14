# frozen_string_literal: true

# Writes the sensitive events listed in JournalEntry::EVENTS to the journal_entries table.
# One subscription for the listed names only, so SQL and other framework events never reach it.
Rails.application.config.after_initialize do
  names = Regexp.union(JournalEntry::EVENTS.keys)
  ActiveSupport::Notifications.subscribe(/\A#{names}\z/) do |name, _started, _finished, _id, payload|
    JournalEntry.record_event(name, payload)
  end
end
