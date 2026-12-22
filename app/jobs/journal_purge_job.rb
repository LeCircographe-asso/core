# frozen_string_literal: true

# Efface les entrées du journal de plus de JournalEntry::RETENTION (2 ans).
class JournalPurgeJob < ApplicationJob
  queue_as :default

  def perform
    deleted = JournalEntry.purge_expired
    Rails.logger.info("[JournalPurgeJob] #{deleted} entries deleted")
  end
end
