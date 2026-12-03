# frozen_string_literal: true

# Réservation de la salle : en cours de construction, désactivée par défaut.
# TODO, not finished: planning view, confirmation email, Google Agenda, data retention (docs/internal/todo.md).
# ROOM_BOOKING_ENABLED=true | 1 | yes | on → formulaire détaillé et écran admin actifs.
Rails.application.config.x.room_booking_enabled =
  %w[true 1 yes on].include?(ENV.fetch("ROOM_BOOKING_ENABLED", "false").to_s.strip.downcase)
