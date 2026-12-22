# frozen_string_literal: true

# Jour particulier d'une réservation : remplace les heures habituelles (ou libère la salle) ce jour-là.
class RoomBookingDay < ApplicationRecord
  belongs_to :room_booking, inverse_of: :days

  validates :date, presence: true
  validates :start_time, :end_time, presence: true, unless: :unused?
  validates :end_time, comparison: { greater_than: :start_time, message: :before_start },
                       if: -> { !unused? && start_time && end_time }
end
