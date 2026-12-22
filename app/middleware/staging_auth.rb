# frozen_string_literal: true

# Middleware pour protéger l'environnement staging
class StagingAuth
  def initialize(app)
    @app = app
  end

  def call(env)
    request = Rack::Request.new(env)

    # Kamal healthcheck + PWA assets (navigateurs / Chrome demandent sans credentials Basic)
    return @app.call(env) if allowlisted_without_basic_auth?(request)

    # Vérifier si c'est l'environnement staging
    if staging_environment?(request)
      # Vérifier l'authentification HTTP Basic
      auth = Rack::Auth::Basic::Request.new(env)

      if auth.provided? && auth.basic? && auth.credentials
        username, password = auth.credentials

        if valid_credentials?(username, password)
          @app.call(env)
        else
          unauthorized_response
        end
      else
        unauthorized_response
      end
    else
      @app.call(env)
    end
  end

  private

  # Aligné sur MaintenanceModeMiddleware#pwa_request? — évite 401 sur /manifest.json etc.
  def allowlisted_without_basic_auth?(request)
    return true if request.path == "/up"

    return false unless %w[GET HEAD].include?(request.request_method)

    %w[
      /manifest
      /manifest.json
      /manifest.webmanifest
      /service-worker
      /service-worker.js
    ].include?(request.path)
  end

  def staging_environment?(request)
    # Vérifier le sous-domaine ou la variable d'environnement
    request.host.start_with?("staging.") ||
      ENV["RAILS_ENV"] == "staging" ||
      ENV["STAGING_MODE"] == "true"
  end

  # Comparaison en temps constant : la durée de la réponse ne dit rien du mot de passe.
  def valid_credentials?(username, password)
    expected = ENV["STAGING_PASSWORD"].to_s
    return false if expected.empty?

    ActiveSupport::SecurityUtils.secure_compare(username.to_s, "staging") &
      ActiveSupport::SecurityUtils.secure_compare(password.to_s, expected)
  end

  def unauthorized_response
    [
      401,
      {
        "WWW-Authenticate" => 'Basic realm="Staging Environment"',
        "Content-Type" => "text/html"
      },
      [ "<h1>Staging Environment - Authentication Required</h1><p>Please enter your staging credentials.</p>" ]
    ]
  end
end
