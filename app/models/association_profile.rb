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
  def noreply_email = settings[:noreply_email]
  def website = settings[:website]
  def siret = settings[:siret].to_s.strip.presence

  def street = settings.dig(:address, :street)
  def postal_code = settings.dig(:address, :postal_code)
  def city = settings.dig(:address, :city)

  # « 97 bis boulevard de Suisse, 31200 Toulouse » (with the country: for structured data and receipts).
  def address(country: false)
    [ street, [ postal_code, city ].compact_blank.join(" "), (settings.dig(:address, :country) if country) ].compact_blank.join(", ")
  end

  def map_lat = settings.dig(:map, :lat)
  def map_lng = settings.dig(:map, :lng)

  # :facebook, :instagram, :whatsapp. An environment variable can still replace one (maintenance page).
  def social(network) = settings.dig(:social, network).presence
end
