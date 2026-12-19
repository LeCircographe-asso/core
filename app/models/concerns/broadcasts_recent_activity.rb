# frozen_string_literal: true

# Keeps the "recent activity" panel of every open dashboard up to date (Admin::RecentActivity).
# Only a signal is sent, never the content: each page then loads its own list, since a volunteer does
# not see what an admin sees. app/javascript/live_frames.js groups signals that come close together.
#
#   broadcasts_recent_activity on_change_of: %i[status]
module BroadcastsRecentActivity
  extend ActiveSupport::Concern

  STREAM = "admin:dashboard"
  FRAME_ID = "recent-activity"

  def self.signal
    Turbo::StreamsChannel.broadcast_action_to(STREAM, action: :reload_frame, target: FRAME_ID, render: false)
  rescue => e
    Rails.logger.warn("[BroadcastsRecentActivity] broadcast skipped: #{e.message}")
  end

  class_methods do
    # on_change_of: the columns the panel shows or filters on.
    def broadcasts_recent_activity(on_change_of:)
      columns = on_change_of.map(&:to_s)
      after_commit -> { BroadcastsRecentActivity.signal }, on: %i[create destroy]
      after_commit -> { BroadcastsRecentActivity.signal }, on: :update, if: -> { saved_changes.keys.intersect?(columns) }
    end
  end
end
