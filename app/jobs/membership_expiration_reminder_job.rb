# frozen_string_literal: true

# Plans the reminders that are due: memberships ending within 30 days, never reminded, not renewed
# since. A day that was missed, or a time when these emails were not open yet (MailAudienceGuard), is
# caught up at the next run. Each email leaves at its own random time during working hours, so that
# they do not all arrive at once; a weekend's wait until Monday.
class MembershipExpirationReminderJob < ApplicationJob
  OPENING_HOUR = 9
  CLOSING_HOUR = 18

  queue_as :default

  # `immediately: true` sends at once, to try the reminders by hand (docs/mailers/mailjet.md).
  def perform(immediately: false)
    return unless MailAudienceGuard.membership_reminders_open?

    Membership.expiration_reminder_due.includes(:person).find_each do |membership|
      next if membership.person&.email.blank?

      options = immediately ? {} : { wait_until: random_working_time }
      UserMailer.membership_expiration_reminder(membership).deliver_later(**options)
      # Timestamp only: an imported membership that no longer validates must not get it every day.
      membership.touch(:expiration_reminder_sent_at) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  private

  def random_working_time(now = Time.current)
    today = now.to_date
    day = today.on_weekday? && now.hour < CLOSING_HOUR ? today : today.next_weekday
    opening = [ day.in_time_zone.change(hour: OPENING_HOUR), now ].max

    rand(opening...day.in_time_zone.change(hour: CLOSING_HOUR))
  end
end
