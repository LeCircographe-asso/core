# frozen_string_literal: true

require_relative "boot"

require "rails/all"
require_relative "../app/middleware/maintenance_mode_middleware"
require_relative "../app/middleware/staging_auth"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Circographe
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    config.i18n.default_locale = :fr
    config.i18n.available_locales = %i[fr en]
    # Until en.yml mirrors all fr keys, :en lookups fall back to French copy.
    config.i18n.fallbacks = { en: %i[fr] }

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Heures saisies et affichées à Paris ; la base reste en UTC.
    config.time_zone = "Europe/Paris"
    # Les colonnes `time` (opening_hours) portent une heure murale sans date : pas de conversion.
    config.active_record.time_zone_aware_types = [ :datetime ]
    # config.eager_load_paths << Rails.root.join("extras")
    # config.action_mailer.default_url_options = { host: "circographe.com" }

    # Identity of the association (config/association.yml), read through AssociationProfile.
    config.x.association = config_for(:association)

    # Sender of every email. Staging and production set their own; never read from a local .env file
    # (dev machines carry a personal Gmail there for SMTP testing).
    # Built once here, reused by staging.rb and production.rb.
    config.x.mailer_sender = "#{config.x.association[:name]} <#{config.x.association[:noreply_email]}>"
    config.action_mailer.default_options = { from: config.x.mailer_sender }

    config.generators do |g|
      g.test_framework :rspec
      g.fixture_replacement :factory_bot, dir: "spec/factories"
    end

    # Don't generate system test files.
    config.generators.system_tests = nil

    # Configure multi-database setup for Rails 8.0
    # SolidCache, SolidQueue, and SolidCable use separate databases

    # Add Tailwind CSS builds path for Propshaft (for all environments)
    config.assets.paths << Rails.root.join("app/assets/builds")

    # Insert maintenance mode middleware at the top so it intercepts all requests
    config.middleware.insert_before 0, MaintenanceModeMiddleware

    # Insert staging auth middleware (only active when RAILS_ENV=staging or STAGING_MODE=true)
    config.middleware.use StagingAuth
  end
end

Rails.application.configure do
  config.hosts << "lecircographe.fr"

  # Indexation Google désactivée tant que le site n'est pas prêt à être référencé.
  # Bascule à true (via variable d'env SEO_INDEXABLE) le jour du lancement SEO.
  config.x.seo_indexable = ActiveModel::Type::Boolean.new.cast(ENV["SEO_INDEXABLE"])

  # Whitelist des actions indexables une fois seo_indexable activé. Volontairement
  # restreinte à la home : indexer les 8 pages publiques ferait remonter Google
  # Sitelinks (liste de sous-pages sous le résultat principal), ce qu'on ne veut
  # pas tant que le contenu de ces pages n'est pas optimisé pour le SEO.
  config.x.seo_indexable_actions = %w[home#index]
end
