# frozen_string_literal: true

# Keeps a counter of the admin sidebar (messages waiting, room requests received) live on every open
# admin page: the count is broadcast again whenever a record is created, deleted or changes status.
#
#   broadcasts_sidebar_badge :contact_messages, -> { pending.count }
module BroadcastsSidebarBadge
  extend ActiveSupport::Concern

  STREAM = "admin:sidebar"

  def self.target(key) = "sidebar-badge-#{key}"

  class_methods do
    def broadcasts_sidebar_badge(key, count)
      after_commit -> { broadcast_sidebar_badge(key, count) },
                   if: -> { previously_new_record? || destroyed? || saved_change_to_status? }
    end
  end

  private

  def broadcast_sidebar_badge(key, count)
    Turbo::StreamsChannel.broadcast_replace_to(
      STREAM,
      target: BroadcastsSidebarBadge.target(key),
      partial: "admin/shared/sidebar_badge",
      locals: { key:, count: self.class.instance_exec(&count) }
    )
  rescue => e
    Rails.logger.warn("[BroadcastsSidebarBadge] broadcast skipped: #{e.message}")
  end
end
