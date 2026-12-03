# frozen_string_literal: true

module EventsHelper
  # Image uploadée (WebP), sinon ancienne URL, sinon photo d'ambiance du site.
  def event_image_source(event, size)
    return size == :card ? event.card_image : event.cover_image if event.image.attached?

    # TODO: drop picture_url once every event uses an uploaded image.
    event.picture_url.presence || hero_image("event_#{size}_#{event.id || event.object_id}".to_sym)
  end

  # « Gratuit », « 10,00 € » ou « 10,00 € · réduit 7,00 € ».
  def event_price_label(event)
    return t("events.booking.free") if event.free?

    label = event_euros(event.price_cents)
    return label unless event.reduced_price_cents

    "#{label} · #{t('events.booking.reduced', price: event_euros(event.reduced_price_cents))}"
  end

  # Données structurées schema.org/Event (résultats enrichis Google).
  def event_structured_data(event)
    data = {
      "@context": "https://schema.org",
      "@type": "Event",
      name: event.title,
      description: event.excerpt.presence,
      startDate: event.date.iso8601,
      endDate: event.ends_at&.iso8601,
      eventStatus: "https://schema.org/EventScheduled",
      eventAttendanceMode: "https://schema.org/OfflineEventAttendanceMode",
      image: (rails_representation_url(event.cover_image) if event.image.attached?),
      location: event_place(event),
      organizer: { "@type": "Organization", name: "Le Circographe", url: root_url },
      offers: event_offers(event)
    }.compact
    # to_json échappe < > & : le contenu ne peut pas fermer la balise.
    tag.script(data.to_json.html_safe, type: "application/ld+json", nonce: content_security_policy_nonce) # rubocop:disable Rails/OutputSafety
  end

  private

  CIRCOGRAPHE_ADDRESS = "97 bis boulevard de Suisse, 31200 Toulouse, France"

  # Lieu saisi = adresse inconnue en structuré : on reprend le texte tel quel plutôt qu'une adresse fausse.
  def event_place(event)
    return { "@type": "Place", name: "Le Circographe", address: CIRCOGRAPHE_ADDRESS } if event.location.blank?

    { "@type": "Place", name: event.location, address: event.location }
  end

  def event_offers(event)
    prices = event.free? ? [ 0 ] : [ event.price_cents, event.reduced_price_cents ].compact.uniq
    prices.map do |cents|
      { "@type": "Offer", price: format("%.2f", cents / 100.0), priceCurrency: "EUR",
        url: event.ticketing_url || event_url(event), availability: "https://schema.org/InStock" }
    end
  end

  def event_euros(cents)
    number_to_currency(cents / 100.0, unit: "€", separator: ",", delimiter: " ", format: "%n %u")
  end
end
