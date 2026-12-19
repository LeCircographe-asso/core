# frozen_string_literal: true

# An email, and a notification on the devices that turned them on.
class MembershipExpirationReminderJob < ApplicationJob
  queue_as :default

  def perform
    memberships = Membership.active.where(ended_at: 30.days.from_now.to_date).includes(person: :user)

    memberships.each do |membership|
      UserMailer.membership_expiration_reminder(membership).deliver_later if membership.person&.email.present?
      notify_devices(membership)
    end
  end

  private

  def notify_devices(membership)
    membership.person&.user&.push_subscriptions&.notify(
      title: I18n.t("push_notifications.membership_expiration.title"),
      body: I18n.t("push_notifications.membership_expiration.body", date: I18n.l(membership.ended_at, format: :long)),
      path: Rails.application.routes.url_helpers.user_path
    )
  end
end
