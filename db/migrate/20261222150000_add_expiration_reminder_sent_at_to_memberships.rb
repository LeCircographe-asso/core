# frozen_string_literal: true

# When the "your membership ends soon" reminder left (MembershipExpirationReminderJob): a reminder
# that could not leave on its day is caught up, and nobody gets it twice.
class AddExpirationReminderSentAtToMemberships < ActiveRecord::Migration[8.1]
  def change
    add_column :memberships, :expiration_reminder_sent_at, :datetime
  end
end
