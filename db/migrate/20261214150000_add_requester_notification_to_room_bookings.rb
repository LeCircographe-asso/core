# frozen_string_literal: true

# Dernier email envoyé au demandeur (statut et date), affiché sur la fiche admin.
class AddRequesterNotificationToRoomBookings < ActiveRecord::Migration[8.1]
  def change
    add_column :room_bookings, :requester_notified_status, :string
    add_column :room_bookings, :requester_notified_at, :datetime
  end
end
