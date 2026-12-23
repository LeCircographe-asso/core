# frozen_string_literal: true

# Middleware pour protéger l'environnement staging
class StagingAuth
  # Shown when the password prompt is cancelled or refused. Self-contained: no stylesheet is served
  # before the password, and the colours are those of the maintenance page.
  UNAUTHORIZED_PAGE = <<~HTML.freeze
    <!DOCTYPE html>
    <html lang="fr">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="robots" content="noindex" />
        <title>Site de test · accès réservé</title>
        <style>
          * { box-sizing: border-box }
          body { font-family: ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, Helvetica, Arial, sans-serif; margin: 0; padding: 24px; background: #f7fafc; color: #0b1220; display: flex; align-items: center; justify-content: center; min-height: 100vh; }
          .card { width: 100%; max-width: 560px; background: #fff; border: 1px solid #cbd5e1; border-radius: 16px; padding: clamp(20px, 3vw, 36px); box-shadow: 0 16px 48px rgba(2,6,23,.06); text-align: center; }
          .pill { display: inline-block; background: rgba(31,92,85,.10); color: #1f5c55; border: 1px solid rgba(31,92,85,.55); border-radius: 999px; padding: 7px 14px; font-size: .92rem; margin-bottom: 16px; font-weight: 700; }
          h1 { margin: 0 0 12px; line-height: 1.2; font-weight: 800; font-size: clamp(1.5rem, 2vw + 1rem, 2rem); }
          p { margin: 0 0 20px; color: #334155; }
          a { display: inline-flex; align-items: center; justify-content: center; height: 48px; padding: 0 18px; border-radius: 12px; text-decoration: none; font-weight: 800; background: #1f5c55; color: #fff; }
          a:hover { background: #164742; }
        </style>
      </head>
      <body>
        <main class="card">
          <div class="pill">Site de test</div>
          <h1>Accès réservé à l'équipe</h1>
          <p>Ce site sert à essayer les nouveautés du Circographe avant leur mise en ligne. Il demande un identifiant et un mot de passe.</p>
          <a href="">Réessayer</a>
        </main>
      </body>
    </html>
  HTML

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
        "Content-Type" => "text/html; charset=utf-8"
      },
      [ UNAUTHORIZED_PAGE ]
    ]
  end
end
