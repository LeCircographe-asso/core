# frozen_string_literal: true

# "Continuer avec Google" (docs/domain/happy_path_flows.md §10). Without GOOGLE_CLIENT_ID and
# GOOGLE_CLIENT_SECRET the app boots and Google refuses the handshake; the google_sign_in switch
# (FeatureFlag) keeps the button hidden until the keys are set.
Rails.application.config.middleware.use OmniAuth::Builder do
  provider :google_oauth2,
           ENV.fetch("GOOGLE_CLIENT_ID", nil),
           ENV.fetch("GOOGLE_CLIENT_SECRET", nil),
           scope: "email,profile",
           prompt: "select_account"
end

# The request phase is a POST with the CSRF token (omniauth-rails_csrf_protection), never a GET link.
OmniAuth.config.allowed_request_methods = [ :post ]
OmniAuth.config.logger = Rails.logger
# Google said no, or the user cancelled: back to the sign-in page with a message, not a Rack error page.
OmniAuth.config.on_failure = ->(env) { OmniauthCallbacksController.action(:failure).call(env) }
