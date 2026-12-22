# frozen_string_literal: true

# Configuration pour l'environnement staging
require_relative "shared"

Rails.application.configure do
  # Use the default credentials secret_key_base for staging
  # Rails will use config/credentials.yml.enc with RAILS_MASTER_KEY
  # Allow ENV override for Docker build (asset compilation)
  # .presence, not ||: an empty (but set) ENV var is truthy in Ruby and would
  # silently poison secret_key_base — every session cookie fails to decrypt,
  # so a fresh session is minted on every single request.
  config.secret_key_base = ENV["SECRET_KEY_BASE"].presence || Rails.application.credentials.secret_key_base

  # Environnement
  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false
  config.public_file_server.enabled = true

  # Logging
  config.log_level = :info
  config.log_tags = [ :request_id ]

  # Cache
  # Solid* comme en production (config/environments/production.rb) : staging répète le vrai boot prod.
  config.cache_store = :solid_cache_store
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }
  config.public_file_server.headers = {
    "Cache-Control" => "public, max-age=#{1.hour.to_i}"
  }

  # Host Authorization : seul le domaine du site est accepté (kamal-proxy le transmet tel quel).
  # /up reste ouvert pour le contrôle de santé de kamal-proxy, qui n'envoie pas ce domaine.
  config.hosts = [ "staging.lecircographe.fr" ]
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }

  # SSL configuration
  config.force_ssl = true
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Mailer
  # Sandbox Mailjet account (same as development) — the association's own
  # Mailjet account isn't accessible yet. Not real prod-grade sending, but
  # unblocks testing the actual email workflow on staging instead of every
  # delivery silently failing against localhost:25 (no smtp_settings at all).
  config.action_mailer.perform_caching = false
  # Comme en production : MAILER_DELIVERIES_ENABLED=false coupe l'envoi (utilisé par
  # docker/local/compose.yml pour qu'une image staging lancée en local n'envoie aucun mail).
  # Défaut true : le staging du VPS continue d'envoyer via Mailjet sandbox.
  config.action_mailer.perform_deliveries = ENV.fetch("MAILER_DELIVERIES_ENABLED", "true") == "true"
  # Aucun mail ne sort du staging vers quelqu'un hors de l'équipe : liste autorisée
  # (MAIL_ALLOWLIST) ou redirection vers une boîte de test (MAIL_REDIRECT_TO), sinon rien.
  # Les rappels d'expiration passent par le même filtre. Voir app/mailers/staging_mail_guard.rb.
  # Rehearsal of production: MailAudienceGuard first (the team only, until a super admin opens the
  # next steps on the feature flags page), then StagingMailGuard on whatever it lets through.
  config.action_mailer.interceptors = %w[MailAudienceGuard StagingMailGuard]
  config.x.mail_audience_guard = true
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = {
    address: "in-v3.mailjet.com",
    port: 587,
    user_name: Rails.application.credentials.dig(:mailjet, :sandbox, :api_key),
    password: Rails.application.credentials.dig(:mailjet, :sandbox, :secret_key),
    authentication: :plain,
    enable_starttls_auto: true
  }
  config.action_mailer.default_url_options = {
    host: "staging.lecircographe.fr",
    protocol: "https"
  }

  # Le domaine lecircographe.fr n'est pas validé sur ce compte Mailjet perso (sandbox) —
  # l'adresse d'expédition doit être une adresse validée sur CE compte, fournie via le secret
  # Kamal MAILER_FROM (config/deploy.staging.yml), jamais depuis un .env local.
  config.action_mailer.default_options = { from: ENV["MAILER_FROM"].presence || config.x.mailer_sender }

  # Active Storage
  config.active_storage.service = :local

  # Database
  config.active_record.dump_schema_after_migration = false

  # Staging specific
  # Note: Custom configs comme staging_mode doivent être définies dans application.rb
  # ou via des initializers si nécessaire

  # Même logger que la production : STDOUT taggé, pour que le request_id (log_tags
  # ci-dessus) apparaisse sur chaque ligne et permette de suivre une requête de bout
  # en bout. L'horodatage vient du journal du VPS (driver journald, voir deploy.staging.yml).
  config.logger = ActiveSupport::TaggedLogging.logger($stdout)
end
