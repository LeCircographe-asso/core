# frozen_string_literal: true

module Admin
  # Fréquentation du site public, lue dans Umami. `status` dit quoi afficher :
  # :ok, :not_configured (clé ou site absent), :access_denied ou :unavailable.
  class AudienceReport
    PERIODS = [ 7, 30, 90 ].freeze
    DEFAULT_PERIOD = 30
    TOP_LIMIT = 10
    CACHE_TTL = 5.minutes

    Day = Data.define(:date, :visitors, :pageviews)

    attr_reader :status, :site, :period

    # site et period viennent de l'URL : une valeur inconnue retombe sur le choix par défaut.
    def initialize(site: nil, period: nil, client: Umami::Client.new)
      @site = [ site, Rails.env, *Umami.sites ].find { |candidate| Umami.sites.include?(candidate) }
      @period = PERIODS.include?(period.to_i) ? period.to_i : DEFAULT_PERIOD
      @client = client
    end

    def call
      @status = load_data
      self
    end

    def visitors = @data["stats"]["visitors"].to_i
    def pageviews = @data["stats"]["pageviews"].to_i
    def previous_visitors = @data["stats"].dig("comparison", "visitors").to_i
    def previous_pageviews = @data["stats"].dig("comparison", "pageviews").to_i
    def maintenance_visitors = @data["maintenance"]["visitors"].to_i
    def maintenance_pageviews = @data["maintenance"]["pageviews"].to_i

    # [[libellé, nombre]] ; libellé nil = visite sans provenance connue.
    def top_pages = rows("pages")
    def top_referrers = rows("referrers")

    # [[clic, nombre]], tous les clics suivis, même à zéro.
    def clicks
      counts = rows("events").to_h
      Umami::EVENTS.map { |event| [ event, counts.fetch(event, 0) ] }.sort_by.with_index { |(_event, count), index| [ -count, index ] }
    end

    # Umami omet les jours sans visite : on les remet à zéro.
    def days
      visitors_by_day = by_day("sessions")
      pageviews_by_day = by_day("pageviews")
      (first_day..Date.current).map do |date|
        Day.new(date: date, visitors: visitors_by_day.fetch(date, 0), pageviews: pageviews_by_day.fetch(date, 0))
      end
    end

    private

    def load_data
      return :not_configured if @site.nil? || Umami.api_key.blank?

      # Une erreur n'est pas mise en cache : la page se rétablit dès qu'Umami répond.
      @data = Rails.cache.fetch([ "admin/audience/v2", @site, @period, Date.current.iso8601 ], expires_in: CACHE_TTL) { fetch_data }
      :ok
    rescue Umami::Client::AccessDenied => e
      log_failure(e, :access_denied)
    rescue Umami::Client::Error => e
      log_failure(e, :unavailable)
    end

    def log_failure(error, status)
      Rails.logger.warn("[umami] audience report: #{error.message}")
      status
    end

    def fetch_data
      {
        "stats" => get("stats"),
        "maintenance" => get("stats", tag: Umami::MAINTENANCE_TAG),
        "series" => get("pageviews", unit: "day"),
        "pages" => get("metrics", type: "path", limit: TOP_LIMIT),
        "referrers" => get("metrics", type: "referrer", limit: TOP_LIMIT),
        "events" => get("metrics", type: "event")
      }
    end

    def get(resource, params = {})
      @client.get("/api/websites/#{Umami.website_id(@site)}/#{resource}", range.merge(params))
    end

    def range
      @range ||= {
        startAt: first_day.in_time_zone.to_i * 1000,
        endAt: Time.current.end_of_day.to_i * 1000,
        timezone: Time.zone.tzinfo.name
      }
    end

    def first_day
      Date.current - (@period - 1)
    end

    def rows(key)
      @data[key].map { |row| [ row["x"].presence, row["y"].to_i ] }
    end

    # « x » porte déjà la date locale demandée par `timezone`, malgré son suffixe Z.
    def by_day(key)
      @data["series"][key].to_h { |point| [ Date.iso8601(point["x"].first(10)), point["y"].to_i ] }
    end
  end
end
