# frozen_string_literal: true

module Backups
  class NightlySnapshotJob < ApplicationJob
    class SnapshotFailed < StandardError; end

    queue_as :default

    # A missed backup must be seen by someone, not buried in the logs: the super admins get an
    # email, and raising marks the job as failed and files it in the admin "Bug reports" screen
    # (config/initializers/automatic_bug_reporting.rb).
    def perform
      result = Backups::NightlySnapshotService.new.call
      return result if result.success?

      alert_super_admins(result.errors)
      raise SnapshotFailed, result.message
    end

    private

    # The bug report must be filed even if the email cannot be queued.
    def alert_super_admins(errors)
      BackupMailer.snapshot_failed(errors).deliver_later
    rescue StandardError => e
      Rails.logger.error("[Backups::NightlySnapshotJob] alert email not queued: #{e.message}")
    end
  end
end
