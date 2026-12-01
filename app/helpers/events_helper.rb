# frozen_string_literal: true

module EventsHelper
  # Image uploadée (WebP), sinon ancienne URL, sinon photo d'ambiance du site.
  def event_image_source(event, size)
    return size == :card ? event.card_image : event.cover_image if event.image.attached?

    event.picture_url.presence || hero_image("event_#{size}_#{event.id || event.object_id}".to_sym)
  end
end
