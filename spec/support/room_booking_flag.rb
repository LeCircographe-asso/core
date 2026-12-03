# frozen_string_literal: true

# Tag `:room_booking_enabled` : la réservation de salle est désactivée par défaut,
# même si ROOM_BOOKING_ENABLED est activé dans le .env local.
RSpec.configure do |config|
  config.around do |example|
    previous = Rails.application.config.x.room_booking_enabled
    Rails.application.config.x.room_booking_enabled = example.metadata[:room_booking_enabled].present?
    example.run
  ensure
    Rails.application.config.x.room_booking_enabled = previous
  end
end
