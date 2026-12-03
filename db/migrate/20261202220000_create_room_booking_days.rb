# Jours particuliers d'une réservation de salle : autres heures, ou salle non utilisée ce jour-là.
class CreateRoomBookingDays < ActiveRecord::Migration[8.1]
  def change
    create_table :room_booking_days do |t|
      t.references :room_booking, null: false, foreign_key: true, index: false
      t.date :date, null: false
      t.time :start_time
      t.time :end_time
      t.boolean :unused, null: false, default: false
      t.timestamps
    end
    add_index :room_booking_days, %i[room_booking_id date], unique: true
  end
end
