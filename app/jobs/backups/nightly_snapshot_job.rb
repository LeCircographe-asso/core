# frozen_string_literal: true

module Backups
  class NightlySnapshotJob < ApplicationJob
    class SnapshotFailed < StandardError; end

    queue_as :default

    # Raising (instead of only logging) marks the job as failed and files it in the admin
    # "Bug reports" screen (config/initializers/automatic_bug_reporting.rb): a missed
    # backup must be seen by someone, not buried in the logs.
    def perform
      result = Backups::NightlySnapshotService.new.call
      return result if result.success?

      raise SnapshotFailed, result.message
    end
  end
end
