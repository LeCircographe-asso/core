# frozen_string_literal: true

# Writes the sensitive events listed in JournalEntry::EVENTS to the journal_entries table.
# One subscription per listed name, so SQL and other framework events never reach it.
Rails.application.config.after_initialize do
  JournalEntry::EVENTS.each_key do |event_name|
    ActiveSupport::Notifications.subscribe(event_name) do |name, _started, _finished, _id, payload|
      JournalEntry.record_event(name, payload)
    end
  end
end
