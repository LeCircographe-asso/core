# frozen_string_literal: true

module Admin
  # Période de la liste des paiements : semaine, mois (par défaut), trimestre, année, tout, ou dates libres.
  # Pour une période calendaire, start_date porte la date de référence : les flèches passent d'une période
  # à la précédente ou à la suivante. Fiche d'une personne ou recherche : toutes les dates par défaut.
  class PaymentPeriod
    CALENDAR = %w[week month quarter year].freeze
    KINDS = (CALENDAR + %w[all custom]).freeze

    attr_reader :kind, :range

    def self.from(params, today: Date.current)
      start_date = parse(params[:start_date])
      end_date = parse(params[:end_date])
      kind = params[:period].to_s
      kind = default_kind(params, start_date, end_date) unless KINDS.include?(kind)
      new(kind: kind, start_date: start_date, end_date: end_date, today: today)
    end

    def self.default_kind(params, start_date, end_date)
      return "custom" if start_date || end_date

      params[:person_id].present? || params[:search].present? ? "all" : "month"
    end

    def self.parse(value)
      Date.iso8601(value.to_s) if value.present?
    rescue Date::Error
      nil
    end

    def initialize(kind:, start_date:, end_date:, today:)
      @kind = kind
      @today = today
      @range = build_range(start_date, end_date)
    end

    def calendar? = kind.in?(CALENDAR)

    # Bornes en heure locale, pour created_at ; nil = pas de filtre de date.
    def time_range
      return unless range

      (range.begin&.beginning_of_day)..(range.end&.end_of_day)
    end

    # Date de départ quand on change de type de période : aujourd'hui si la période affichée le contient.
    def reference_date
      return unless range

      range.cover?(@today) ? @today : range.begin || range.end
    end

    # Paramètres de la période voisine (-1 précédente, +1 suivante) ; nil après la période en cours.
    def shift_params(step)
      return unless calendar?

      anchor = range.begin.advance(unit => step * amount)
      return if step.positive? && anchor > @today

      { period: kind, start_date: anchor.iso8601 }
    end

    private

    def build_range(start_date, end_date)
      case kind
      when *CALENDAR then (start_date || @today).public_send(:"all_#{kind}")
      when "custom"
        return if start_date.nil? && end_date.nil?

        start_date, end_date = end_date, start_date if start_date && end_date && start_date > end_date
        start_date..end_date
      end
    end

    def unit = kind == "week" ? :weeks : kind == "year" ? :years : :months
    def amount = kind == "quarter" ? 3 : 1
  end
end
