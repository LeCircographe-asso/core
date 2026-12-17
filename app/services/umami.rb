# frozen_string_literal: true

# Réglages Umami (mesure d'audience, docs/operations/analytics.md), lus dans les credentials :
#   umami:
#     api_key: umami_…            # lecture des chiffres (Admin::AudienceReport), compte « view-only »
#     staging: { website_id: … }
#     production: { website_id: … }
module Umami
  URL = "https://analytics.lecircographe.fr"
  # Marque les visites reçues par la page de maintenance, pour les compter à part.
  MAINTENANCE_TAG = "maintenance"
  SITES = %w[production staging].freeze
  # Clics comptés (data-audience-event, app/javascript/audience.js) : ceux que notre base ne voit pas.
  EVENTS = %w[signup ticketing whatsapp instagram facebook].freeze

  def self.website_id(site)
    credential(site.to_sym, :website_id)
  end

  # Site où envoyer les visites : nil hors staging/production, pour que le poste de dev ne compte rien.
  def self.tracked_website_id
    website_id(Rails.env) if Rails.env.staging? || Rails.env.production?
  end

  # Hôte public de l'environnement, passé à `data-domains` : une image lancée ailleurs
  # (Docker en local) avec les mêmes credentials n'envoie rien dans les vrais chiffres.
  def self.domain
    Rails.application.config.action_mailer.default_url_options&.dig(:host)
  end

  def self.api_key
    credential(:api_key)
  end

  def self.sites
    SITES.select { |site| website_id(site).present? }
  end

  # Credentials illisibles = pas de mesure : la page de maintenance doit s'afficher quand même.
  def self.credential(*path)
    Rails.application.credentials.dig(:umami, *path)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end
  private_class_method :credential
end
