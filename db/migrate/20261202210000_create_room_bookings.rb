# Demandes de réservation de la salle (temps d'accueil en création), étape 1 : suivi en backoffice.
class CreateRoomBookings < ActiveRecord::Migration[8.1]
  def change
    create_table :room_bookings do |t|
      t.references :contact_message, foreign_key: true, index: { unique: true }
      t.references :updated_by_user, foreign_key: { to_table: :users }
      t.string :contact_name, null: false
      t.string :contact_email, null: false
      t.string :project_name, null: false
      t.text :description
      t.integer :participants_count
      t.text :technical_needs
      t.date :starts_on, null: false
      t.date :ends_on, null: false
      t.time :daily_start_time
      t.time :daily_end_time
      t.integer :status, default: 0, null: false
      t.text :internal_notes
      t.timestamps
    end
    add_index :room_bookings, %i[status starts_on]
  end
end
