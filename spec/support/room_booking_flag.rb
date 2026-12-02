# frozen_string_literal: true

# Tag `:room_booking_enabled` : la réservation de salle est désactivée par défaut.
RSpec.configure do |config|
  config.around(:each, :room_booking_enabled) do |example|
    previous = Rails.application.config.x.room_booking_enabled
    Rails.application.config.x.room_booking_enabled = true
    example.run
  ensure
    Rails.application.config.x.room_booking_enabled = previous
  end
end
