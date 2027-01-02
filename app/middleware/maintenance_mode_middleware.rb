# frozen_string_literal: true

class MaintenanceModeMiddleware
  # L'adresse demandée n'est pas envoyée : elle peut contenir un code secret (mot de passe oublié…).
  COUNT_MAINTENANCE_VISIT = <<~JS.squish
    addEventListener("DOMContentLoaded", () => window.umami?.track((page) => {
      const referrer = document.referrer ? new URL(document.referrer).origin : "";
      return { ...page, url: "/maintenance", referrer: referrer === location.origin ? "" : referrer };
    }))
  JS

  # Same registration as app/javascript/application.js, which this page does not load: with the
  # manifest link, it lets the browser offer the installation while the site is closed.
  REGISTER_SERVICE_WORKER = <<~JS.squish
    if ("serviceWorker" in navigator) {
      addEventListener("load", () => navigator.serviceWorker.register("/service-worker", { scope: "/" }).catch(() => {}))
    }
  JS

  def initialize(app)
    @app = app
  end

  def call(env)
    request = Rack::Request.new(env)

    if maintenance_enabled? && !allowlisted_request?(request) && !team_request?(env, request)
      return landing_page?(request) ? landing_response : maintenance_response
    end

    @app.call(env)
  end

  private

  def maintenance_enabled?
    env_enabled = truthy_env?(ENV.fetch("MAINTENANCE_MODE", nil))

    file_enabled = maintenance_flag_enabled?

    env_enabled || file_enabled
  end

  # Before the opening, MAINTENANCE_LANDING_PAGE turns the home address alone into a page that presents
  # the association and answers 200: Google never indexes a 503. Visitors and search engines get the same
  # page. The flag file (bin/maintenance, a real outage) still closes everything with a 503.
  def landing_page?(request)
    request.path == "/" && get_or_head?(request) &&
      truthy_env?(ENV.fetch("MAINTENANCE_LANDING_PAGE", nil)) && !maintenance_flag_enabled?
  end

  # Decision of 2026-12-22: while the site is closed to the public, the team works behind the page.
  # The sign-in and password pages stay reachable (a new admin chooses a password from the link received),
  # and a signed-in volunteer, admin or super admin sees the real site. Anyone else, signed in or not,
  # keeps seeing the maintenance page.
  TEAM_DOOR = %r{\A/(session(/new)?|admin/session(/new)?|passwords(/.*)?)\z}

  def team_request?(env, request)
    return true if TEAM_DOOR.match?(request.path)

    # On a copy of the env: the cookie jar built here must not be the one the application then uses.
    session_id = ActionDispatch::Request.new(env.dup).cookie_jar.signed[:session_id]
    session = session_id && Session.includes(:user).find_by(id: session_id)
    user = session&.user
    user.present? && !user.deleted? && !session.idle_expired? && user.can?("admin_zone.access")
  rescue StandardError
    false
  end

  def allowlisted_request?(request)
    healthcheck?(request) || pwa_request?(request) || static_asset_request?(request)
  end

  def healthcheck?(request)
    request.path == "/up"
  end

  def pwa_request?(request)
    return false unless get_or_head?(request)

    pwa_paths = [
      "/manifest",
      "/manifest.json",
      "/manifest.webmanifest",
      "/service-worker",
      "/service-worker.js"
    ]

    pwa_paths.include?(request.path)
  end

  # Assets Propshaft (/assets/...) + favicon : la page de maintenance est
  # auto-suffisante (logo en data URI, icônes SVG inline), mais si
  # inline_asset_data échoue, son fallback asset_path pointe vers /assets/...
  # — sans ça l'image serait cassée pendant toute la maintenance. /robots.txt
  # est inclus pour que Google puisse toujours le lire (sinon 503 dessus aussi,
  # ambigu pour Search Console — voir public/robots.txt).
  def static_asset_request?(request)
    return false unless get_or_head?(request)

    request.path.start_with?("/assets/") || %w[/icon.png /icon.svg /email-logo.png /email-icon.png /robots.txt].include?(request.path)
  end

  def get_or_head?(request)
    %w[GET HEAD].include?(request.request_method)
  end

  def maintenance_response
    body = page(
      title: "Le site est en maintenance", pill: "Maintenance en cours", heading: "Nous revenons très vite",
      intro: '<p class="lead">Merci pour ta patience. En attendant, retrouve‑nous sur nos réseaux&nbsp;:</p>'
    )

    [ 503, page_headers.merge("Retry-After" => "300"), [ body ] ]
  end

  def landing_response
    email = ERB::Util.html_escape(AssociationProfile.email)
    body = page(
      title: "#{brand_name} – Lieu de cirque à Toulouse", pill: "Notre nouveau site arrive bientôt",
      heading: "Lieu de cirque vivant à Toulouse",
      head: <<~HTML,
        <meta name="description" content="#{ERB::Util.html_escape(I18n.t("views.home.index.meta_description", locale: :fr))}" />
        <link rel="canonical" href="https://#{ERB::Util.html_escape(AssociationProfile.website)}/" />
      HTML
      intro: <<~HTML
        <p class="lead">Un lieu associatif pour s'entraîner, participer à des ateliers et se rencontrer, à tous les niveaux.</p>
        <p class="contact">#{ERB::Util.html_escape(AssociationProfile.address)}<br /><a href="mailto:#{email}">#{email}</a></p>
        <p class="lead">En attendant le nouveau site, retrouve‑nous sur nos réseaux&nbsp;:</p>
      HTML
    )

    [ 200, page_headers, [ body ] ]
  end

  def page_headers
    {
      "Content-Type" => "text/html; charset=utf-8",
      "Cache-Control" => "no-store, no-cache, must-revalidate, max-age=0"
    }
  end

  def page(title:, pill:, heading:, intro:, head: "")
    logo_src = inline_asset_data("logo.webp") || asset_path("logo.webp")
    <<~HTML
      <!DOCTYPE html>
      <html lang="fr">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1" />
          <title>#{title}</title>
          #{head}
          <link rel="manifest" href="/manifest.json" />
          <meta name="theme-color" content="#1F5C55" />
          <link rel="icon" href="/icon.png" type="image/png" />
          <link rel="apple-touch-icon" href="/icon.png" />
          <style>
            /* Contraste et lisibilité renforcés + tailles cohérentes */
            :root { --bg: #f7fafc; --panel: #ffffff; --text: #0b1220; --muted: #334155; --border: #cbd5e1; --accent: #1f5c55; --accent-dark: #164742; }
            * { box-sizing: border-box }
            body { font-family: ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, Helvetica, Arial, Noto Sans, "Apple Color Emoji", "Segoe UI Emoji"; margin: 0; padding: 24px; background: var(--bg); color: var(--text); display: flex; align-items: center; justify-content: center; min-height: 100vh; }
            .card { width: 100%; max-width: 840px; background: var(--panel); border: 1px solid var(--border); border-radius: 16px; padding: clamp(20px, 3vw, 36px); box-shadow: 0 16px 48px rgba(2,6,23,.06); text-align: center; }
            .logo {
              width: clamp(160px, 22vw, 260px);
              height: auto;
              display: inline-block;
              margin-bottom: 16px;
              object-fit: contain;
            }
            .brand { font-weight: 800; letter-spacing: .2px; color: var(--text); font-size: clamp(1rem, 1.1vw + .7rem, 1.15rem); margin-bottom: 6px; }
            h1 { margin: 0 0 12px; line-height: 1.2; font-weight: 800; font-size: clamp(1.8rem, 2.6vw + 1rem, 2.6rem); }
            p.lead { margin: 0 6px 22px; color: var(--muted); font-size: clamp(1rem, .4vw + .9rem, 1.08rem); }
            p.contact { margin: 0 6px 22px; color: var(--text); font-size: 1.08rem; font-weight: 600; line-height: 1.7; }
            p.contact a { color: var(--accent); }
            .pill { display: inline-block; background: rgba(31,92,85,0.10); color: var(--accent); border: 1px solid rgba(31,92,85,0.55); border-radius: 999px; padding: 7px 14px; font-size: .92rem; margin-bottom: 16px; font-weight: 700; }
            .actions { display: grid; gap: 14px; margin-top: 20px; }
            .actions.social { grid-template-columns: 1fr; }
            @media (min-width: 640px) { .actions.social { grid-template-columns: repeat(3, 1fr) } }
            .actions.google { grid-template-columns: 1fr; margin-top: 16px; }
            .btn { display: inline-flex; align-items: center; justify-content: center; gap: 10px; height: 56px; padding: 0 18px; border-radius: 12px; text-decoration: none; font-weight: 800; font-size: 1rem; border: 2px solid var(--border); color: var(--text); background: #ffffff; transition: transform .06s ease, background .2s ease, border-color .2s ease; }
            .btn:hover { transform: translateY(-1px); border-color: #94a3b8; background: #f1f5f9; }
            .btn.primary { background: var(--accent); color: #ffffff; border-color: var(--accent); }
            .btn.primary:hover { background: var(--accent-dark); border-color: var(--accent-dark); }
            .small { font-size: .86rem; color: #5b677a; margin-top: 22px; }
            .icon { width: 22px; height: 22px; display: inline-block; overflow: visible; }
          </style>
          #{analytics_tag}
          <script>#{REGISTER_SERVICE_WORKER}</script>
        </head>
        <body>
          <div class="card">
            <img class="logo" src="#{logo_src}" alt="Logo #{brand_name}" width="72" height="72" />
            <div class="brand">#{brand_name}</div>
            <div class="pill" aria-live="polite">#{pill}</div>
            <h1>#{heading}</h1>
            #{intro}

            <div class="actions social">
              <a class="btn" href="#{instagram_url}" target="_blank" rel="noopener" aria-label="Nous suivre sur Instagram">
                <svg class="icon" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M7 2h10a5 5 0 0 1 5 5v10a5 5 0 0 1-5 5H7a5 5 0 0 1-5-5V7a5 5 0 0 1 5-5z" stroke="#1f2937" stroke-width="1.5"/><path d="M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z" stroke="#1f2937" stroke-width="1.5"/><circle cx="17.5" cy="6.5" r="1.25" fill="#1f2937"/></svg>
                Instagram
              </a>
              <a class="btn" href="#{whatsapp_url}" target="_blank" rel="noopener" aria-label="Rejoindre notre groupe WhatsApp">
                <svg class="icon" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
                  <path fill="#25D366" d="M12.04 2.01c-5.51 0-9.98 4.46-9.98 9.96 0 1.76.46 3.4 1.26 4.83L2 22l5.33-1.38c1.38.75 2.97 1.18 4.66 1.18 5.51 0 9.98-4.46 9.98-9.96s-4.47-9.83-9.93-9.83h-.01z"/>
                  <path fill="#fff" d="M17.57 14.45c-.1.27-.58.53-.82.57-.22.04-.5.08-.81-.05-.19-.08-.43-.15-.74-.3-1.3-.57-2.14-1.01-3.05-1.94-.24-.26-.58-.67-.83-1.06-.23-.36-.37-.65-.5-.92-.13-.27-.03-.6.1-.84.12-.23.28-.53.42-.68.14-.15.23-.23.33-.23h.24c.08 0 .18 0 .27.2.1.23.34.8.38.86.03.07.06.15.01.24-.05.1-.08.16-.16.25l-.12.14c-.08.08-.16.17-.07.33.1.16.45.74 1.06 1.2.73.55 1.35.73 1.55.82.2.08.31.06.43-.04.12-.1.5-.58.63-.78.13-.2.27-.17.45-.1.19.07 1.18.56 1.38.66.2.1.33.15.38.23.05.08.05.49-.05.76z"/>
                </svg>
                WhatsApp
              </a>
              <a class="btn" href="#{facebook_url}" target="_blank" rel="noopener" aria-label="Nous suivre sur Facebook">
                <svg class="icon" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M14 9h3V6h-3c-1.7 0-3 1.3-3 3v2H8v3h3v7h3v-7h3l1-3h-4V9c0-.6.4-1 1-1z" fill="#1f2937"/></svg>
                Facebook
              </a>
            </div>

            <div class="actions google">
              <a class="btn primary" href="#{google_url}" target="_blank" rel="noopener" aria-label="Laisser un avis Google">
                <svg class="icon" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path fill="#fff" d="M21.35 11.1H12v2.9h5.3c-.23 1.47-1.6 4.3-5.3 4.3-3.2 0-5.8-2.65-5.8-5.9s2.6-5.9 5.8-5.9c1.83 0 3.05.78 3.75 1.45l2.56-2.47C16.6 3.45 14.5 2.5 12 2.5 6.98 2.5 2.9 6.58 2.9 11.6s4.08 9.1 9.1 9.1c5.25 0 8.7-3.68 8.7-8.86 0-.6-.06-1.06-.15-1.74z"/></svg>
                Laisser un avis Google
              </a>
            </div>
            <p style="margin-top:28px;font-size:14px"><a href="/session/new" style="color:var(--muted)">Accès équipe</a></p>
          </div>
        </body>
      </html>
    HTML
  end

  # Umami compte aussi les visites reçues pendant la maintenance, marquées à part (data-tag).
  # Une mesure en panne ne doit jamais empêcher la page de s'afficher.
  def analytics_tag
    website_id = Umami.tracked_website_id
    return "" if website_id.blank?

    script = ActionController::Base.helpers.tag.script(
      defer: true, src: "#{Umami::URL}/script.js",
      data: { website_id: website_id, domains: Umami.domain, tag: Umami::MAINTENANCE_TAG, auto_track: false }
    )
    "#{script}<script>#{COUNT_MAINTENANCE_VISIT}</script>"
  rescue StandardError
    ""
  end

  def maintenance_flag_enabled?
    maintenance_flag_paths.any? do |path|
      next false unless File.exist?(path)

      content = File.read(path).strip.downcase
      content.empty? || content == "true"
    end
  rescue StandardError
    false
  end

  def maintenance_flag_paths
    @maintenance_flag_paths ||= [
      Rails.root.join("tmp/maintenance.flag").to_s,
      "/tmp/maintenance"
    ]
  end

  def truthy_env?(value)
    return false if value.nil?

    value.to_s.strip.casecmp("true").zero?
  end

  def google_url
    url = ENV["GOOGLE_PAGE_URL"].to_s.strip
    url.empty? ? "https://share.google/ljLBRjVB5FoNNJV3o" : url
  end

  def brand_name
    ERB::Util.html_escape(AssociationProfile.name)
  end

  def instagram_url
    url = ENV["INSTAGRAM_URL"].to_s.strip
    url.empty? ? AssociationProfile.social(:instagram).to_s : url
  end

  def whatsapp_url
    url = ENV["WHATSAPP_COMMUNITY_URL"].to_s.strip
    url.empty? ? AssociationProfile.social(:whatsapp).to_s : url
  end

  def facebook_url
    url = ENV["FACEBOOK_URL"].to_s.strip
    url.empty? ? AssociationProfile.social(:facebook).to_s : url
  end

  # Auto-redirect supprimé selon la demande
  def auto_redirect_meta
    ""
  end

  def asset_path(name)
    ActionController::Base.helpers.asset_path(name)
  rescue StandardError
    "/assets/#{name}"
  end

  def inline_asset_data(name)
    path = File.join(Rails.root.to_s, "app", "assets", "images", name)
    return nil unless File.file?(path)

    mime = case File.extname(name).downcase
    when ".webp" then "image/webp"
    when ".png" then "image/png"
    when ".jpg", ".jpeg" then "image/jpeg"
    when ".svg" then "image/svg+xml"
    else "application/octet-stream"
    end

    data = ::Base64.strict_encode64(File.binread(path))
    "data:#{mime};base64,#{data}"
  rescue StandardError
    nil
  end
end
