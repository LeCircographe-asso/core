# frozen_string_literal: true

# Plans the reminders of the day (memberships ending in 30 days). Each email leaves at its own random
# time during working hours, so that they do not all arrive at once; a weekend's wait until Monday.
# The devices that turned notifications on get one as well, when the job runs.
class MembershipExpirationReminderJob < ApplicationJob
  OPENING_HOUR = 9
  CLOSING_HOUR = 18

  queue_as :default

  # `immediately: true` sends at once, to try the reminders by hand (docs/mailers/mailjet.md).
  def perform(immediately: false)
    memberships = Membership.active.where(ended_at: 30.days.from_now.to_date).includes(person: :user)

    memberships.each do |membership|
      send_email(membership, immediately) if membership.person&.email.present?
      notify_devices(membership)
    end
  end

  private

  def send_email(membership, immediately)
    options = immediately ? {} : { wait_until: random_working_time }
    UserMailer.membership_expiration_reminder(membership).deliver_later(**options)
  end

  def notify_devices(membership)
    membership.person&.user&.push_subscriptions&.notify(
      title: I18n.t("push_notifications.membership_expiration.title"),
      body: I18n.t("push_notifications.membership_expiration.body", date: I18n.l(membership.ended_at, format: :long)),
      path: Rails.application.routes.url_helpers.user_path
    )
  end

  def random_working_time(now = Time.current)
    today = now.to_date
    day = today.on_weekday? && now.hour < CLOSING_HOUR ? today : today.next_weekday
    opening = [ day.in_time_zone.change(hour: OPENING_HOUR), now ].max

    rand(opening...day.in_time_zone.change(hour: CLOSING_HOUR))
  end
end
