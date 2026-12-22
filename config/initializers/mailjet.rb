# frozen_string_literal: true

require "mailjet"
Mailjet.configure do |config|
  config.api_key = ENV.fetch("MJ_APIKEY_PUBLIC", nil)
  config.secret_key = ENV.fetch("MJ_APIKEY_PRIVATE", nil)
  config.default_from = Rails.configuration.x.association[:noreply_email]
  # Mailjet API v3.1 is at the moment limited to Send API.
  # We’ve not set the version to it directly since there is no other endpoint in that version.
  # We recommend you create a dedicated instance of the wrapper set with it to send your emails.
  # If you're only using the gem to send emails, then you can safely set it to this version.
  # Otherwise, you can remove the dedicated line into config/initializers/mailjet.rb.
  config.api_version = "v3.1"
end
