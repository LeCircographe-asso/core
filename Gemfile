# frozen_string_literal: true

source "https://rubygems.org"

ruby "4.0.10"

# Core Rails gems
gem "bootsnap", require: false # Reduces boot times through caching
gem "csv" # Ruby 4+: stdlib gem, required for Admin::ExportsController and others
gem "rails", "~> 8.1.3"
gem "rails-i18n", "~> 8.1.2"
gem "stringio", "~> 3.2.1"

# Database and ORM
gem "bcrypt", "~> 3.1.7" # For password hashing
gem "sqlite3", ">= 2.1"
gem "tzinfo-data", platforms: %i[windows jruby] # Timezone data

# Asset Pipeline and Frontend
gem "aws-sdk-s3", require: false # Active Storage archive service (HD originals of gallery photos)
gem "image_processing", "~> 2.3" # For Active Storage image processing (>= 2.0.3: security fixes)
gem "importmap-rails" # JavaScript module imports
gem "propshaft" # Modern asset pipeline
gem "ruby-vips", ">= 2.2" # libvips binding (image_processing 2.x no longer pulls it in)
gem "stimulus-rails" # Hotwire's JavaScript framework
gem "tailwindcss-rails", "~> 4.7" # CSS framework
gem "turbo-rails" # Hotwire's SPA accelerator
gem "view_component" # Modular UI components

# Server and Performance
gem "puma", ">= 7.2.1" # Web server
gem "thruster", require: false # HTTP asset caching for Puma

# Background Jobs and Caching
gem "solid_cable" # Database-backed Action Cable
gem "solid_cache" # Database-backed cache
gem "solid_queue" # Database-backed job queue

# Pagination
# Pagy 43+ supprime extras/bootstrap et Pagy::Backend — migration non triviale ; rester en 6.x jusqu’à refonte.
gem "pagy", "~> 43.8"

# API and External Services
gem "json", ">= 2.19.2" # Pin patched version for security advisories
gem "mailjet" # Email service
gem "omniauth-google-oauth2" # "Continuer avec Google" (docs/domain/happy_path_flows.md §10)
gem "omniauth-rails_csrf_protection" # CSRF protection for the OmniAuth request phase
gem "rack-cors" # Cross-Origin Resource Sharing
gem "web-push", "~> 3.1" # Web Push (RFC 8030, VAPID): notifications of the installed app, see docs/development/push_notifications.md

# Development and Testing
group :development, :test do
  gem "brakeman", require: false # Security scanner
  gem "bundler-audit", require: false # Security audit for gems
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"
  gem "dotenv-rails" # Environment variables
  gem "faker" # Generate fake data
  gem "rubocop" # Code linter
  gem "rubocop-rails-omakase", require: false # Rails-specific linting
  gem "rubocop-rake", require: false

  # RSpec testing framework - ESSENTIELS
  gem "factory_bot_rails"
  gem "guard", require: false
  gem "guard-rspec", require: false
  gem "rspec-rails", "~> 8.1.0"
  gem "shoulda-matchers" # Pour tester les validations Rails
  # gem "database_cleaner-active_record"  # Nettoyage de DB entre tests
end

group :development do
  gem "letter_opener_web" # Preview emails in browser
  gem "web-console" # Interactive console
end

group :test do
  # Tests système / Capybara
  gem "capybara"
  gem "rails-controller-testing"
  gem "selenium-webdriver"
  gem "simplecov", require: false # Couverture de code
end

# Deployment
gem "kamal", require: false # Docker deployment

gem "litestream", "~> 0.16.2"

# PDF generation (reçus de don) - pur Ruby, aucune dépendance système/Node
gem "prawn"
