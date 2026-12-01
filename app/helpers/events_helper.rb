# frozen_string_literal: true

module EventsHelper
  # Image uploadée (WebP), sinon ancienne URL, sinon photo d'ambiance du site.
  def event_image_source(event, size)
    return size == :card ? event.card_image : event.cover_image if event.image.attached?

    event.picture_url.presence || hero_image("event_#{size}_#{event.id || event.object_id}".to_sym)
  end

  # « Gratuit », « 10,00 € » ou « 10,00 € · réduit 7,00 € ».
  def event_price_label(event)
    return t("events.booking.free") if event.free?

    label = event_euros(event.price_cents)
    return label unless event.reduced_price_cents

    "#{label} · #{t('events.booking.reduced', price: event_euros(event.reduced_price_cents))}"
  end

  private

  def event_euros(cents)
    number_to_currency(cents / 100.0, unit: "€", separator: ",", delimiter: " ", format: "%n %u")
  end
end
