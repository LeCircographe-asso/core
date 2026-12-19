# frozen_string_literal: true

# Mot de l'équipe joint au dernier email envoyé au demandeur, affiché sur la fiche admin.
class AddRequesterNotifiedNoteToRoomBookings < ActiveRecord::Migration[8.1]
  def change
    add_column :room_bookings, :requester_notified_note, :text
  end
end
