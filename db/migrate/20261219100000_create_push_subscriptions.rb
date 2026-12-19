# frozen_string_literal: true

# One row per device that accepted notifications (docs/development/push_notifications.md): the address
# given by Apple, Google or Mozilla for that device, and the two keys that encrypt what is sent to it.
class CreatePushSubscriptions < ActiveRecord::Migration[8.1]
  def change
    create_table :push_subscriptions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :endpoint, null: false
      t.string :p256dh_key, null: false
      t.string :auth_key, null: false
      t.string :user_agent

      t.timestamps
    end
    add_index :push_subscriptions, :endpoint, unique: true
  end
end
