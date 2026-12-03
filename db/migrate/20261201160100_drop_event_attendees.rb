# Jamais utilisée : la billetterie passe par un lien externe (HelloAsso), décision E8.
class DropEventAttendees < ActiveRecord::Migration[8.1]
  def change
    drop_table :event_attendees do |t|
      t.references :event, null: false
      t.boolean :interested, default: false
      t.references :payment
      t.references :user, null: false
      t.timestamps
    end
  end
end
