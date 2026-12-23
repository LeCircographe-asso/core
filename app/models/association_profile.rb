# frozen_string_literal: true

# The association running this installation, as described in config/association.yml.
# Views use the `association` helper; elsewhere call AssociationProfile directly.
module AssociationProfile
  module_function

  def settings
    Rails.configuration.x.association
  end

  def name = settings[:name]
  def short_name = settings[:short_name]
  def description = settings[:description]
  def email = settings[:email]
  def sender_email = settings[:sender_email]
  def gmail_account = settings[:gmail_account].to_s.strip.presence
  def website = settings[:website]
  def siret = settings[:siret].to_s.strip.presence

  def street = settings.dig(:address, :street)
  def postal_code = settings.dig(:address, :postal_code)
  def city = settings.dig(:address, :city)

  # « 97 bis boulevard de Suisse, 31200 Toulouse » (with the country: for structured data and receipts).
  def address(country: false) = join_address(settings[:address], country:)

  # Registered office (legal pages, donation receipts); the address above when not filled in.
  def registered_office(country: false)
    join_address(settings[:registered_office], country:).presence || address(country:)
  end

  def map_lat = settings.dig(:map, :lat)
  def map_lng = settings.dig(:map, :lng)

  # :facebook, :instagram, :whatsapp. An environment variable can still replace one (maintenance page).
  # The WhatsApp link can be changed from the back office (SiteSetting); the file keeps the default.
  def social(network)
    (SiteSetting.get(:whatsapp_url) if network.to_sym == :whatsapp) || settings.dig(:social, network).presence
  end

  def join_address(parts, country:)
    parts ||= {}
    [ parts[:street], [ parts[:postal_code], parts[:city] ].compact_blank.join(" "), (parts[:country] if country) ]
      .compact_blank.join(", ")
  end
  private_class_method :join_address
end
