# frozen_string_literal: true

# The evening before a published event: a notification to the accounts that clicked
# « Je suis intéressé » and turned notifications on (docs/development/push_notifications.md).
class EventReminderJob < ApplicationJob
  queue_as :default

  def perform
    Event.published.where(date: Date.tomorrow.all_day).find_each do |event|
      PushSubscription.where(user: User.not_deleted.where(id: event.event_interests.select(:user_id))).notify(
        title: event.name,
        body: [ I18n.t("push_notifications.event_reminder.body", time: I18n.l(event.date, format: "%-Hh%M")), event.location ].compact_blank.join(" · "),
        path: Rails.application.routes.url_helpers.event_path(event)
      )
    end
  end
end
