# frozen_string_literal: true

# When the Circus members were notified of the current closure: it is announced once
# (docs/development/push_notifications.md). Empty again as soon as the closure changes.
class AddAnnouncedAtToExceptionalClosures < ActiveRecord::Migration[8.1]
  def change
    add_column :exceptional_closures, :announced_at, :datetime
  end
end
