# frozen_string_literal: true

# Ce que donne une formule de cotisation, choisi librement par un admin :
# - sa durée : `duration_value` + `duration_unit` (« 90 day », « 1 year ») ; vide = sans expiration ;
# - ses séances : `sessions_count` ; vide = illimitées ;
# - `lendable` : le carnet peut servir à quelqu'un d'autre.
# Le code demande ce qu'elle donne, jamais son nom.
module ContributionTerms
  extend ActiveSupport::Concern

  UNITS = %w[day month year].freeze
  # Les quatre formules d'origine. Écrire `duration: :annual` (seeds, specs) remplit le reste.
  PRESETS = {
    "day" => { duration_value: 1, duration_unit: "day", sessions_count: 1, lendable: false },
    "trimester" => { duration_value: 90, duration_unit: "day", sessions_count: nil, lendable: false },
    "annual" => { duration_value: 1, duration_unit: "year", sessions_count: nil, lendable: false },
    "pack10" => { duration_value: nil, duration_unit: nil, sessions_count: 10, lendable: true }
  }.freeze

  included do
    # Carnets : plusieurs séances à utiliser.
    scope :packs, -> { where("contribution_formulas.sessions_count > 1") }
    scope :not_packs, -> { where("contribution_formulas.sessions_count IS NULL OR contribution_formulas.sessions_count = 1") }

    validates :duration_value, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1000 }, allow_nil: true
    validates :duration_unit, inclusion: { in: UNITS }, if: :duration_value?
    validates :sessions_count, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
    validate :gives_something_limited
    validate :lendable_is_a_pack

    before_validation :match_terms_and_duration
  end

  class_methods do
    # De la plus courte à la plus longue, puis les carnets.
    def by_terms
      includes(:rate).sort_by { |formula| [ formula.pack? ? 1 : 0, formula.length_in_days, formula.sessions_count.to_i, formula.price_cents, formula.id ] }
    end
  end

  def duration=(value)
    super
    assign_attributes(PRESETS[duration]) if duration
  end

  def limited_sessions?
    sessions_count.present?
  end

  def pack?
    sessions_count.to_i > 1
  end

  def single_session?
    sessions_count == 1
  end

  def expires?
    duration_value.present?
  end

  def same_day?
    duration_value == 1 && duration_unit == "day"
  end

  # Dernier jour : 1 jour = le jour même, sinon de date à date (un mois pris le 12 va jusqu'au 12).
  def expires_at_from(date)
    return unless expires?

    same_day? ? date.end_of_day : date.advance("#{duration_unit}s": duration_value)
  end

  # Pour comparer deux formules : 12 mois = 1 an, 3 mois = 90 jours.
  def length_in_days
    return Float::INFINITY unless expires?

    start = Date.new(2001, 1, 1)
    (start.advance("#{duration_unit}s": duration_value) - start).to_i
  end

  # Passer de celle-ci à `other` en cours de route : vers une formule illimitée, plus longue si celle-ci
  # l'est déjà (un carnet, lui, est mis de côté puis rendu). Jamais depuis une séance unique.
  def upgradable_to?(other)
    return false if single_session? || other.limited_sessions?

    limited_sessions? || other.length_in_days > length_in_days
  end

  # "day", "trimester", "annual" ou "pack10" si c'est exactement l'une d'elles, sinon nil.
  def preset
    terms = attributes.symbolize_keys.slice(:duration_value, :duration_unit, :sessions_count, :lendable)
    PRESETS.key(terms)
  end

  # Le nom de la formule d'origine, ou celui donné par l'admin.
  def duration_humanized
    preset ? self.class.humanize_contribution_duration(preset) : name
  end

  # Pas renommée par un admin : la page Adhérer garde ses textes traduits.
  def original_name?
    preset.present? && name == duration_humanized
  end

  # « Séances illimitées pendant 1 an », « 10 séances, sans expiration », « 5 séances, à utiliser en 3 mois ».
  def terms
    scope = "contribution_terms"
    sessions = limited_sessions? ? I18n.t("#{scope}.sessions", count: sessions_count) : I18n.t("#{scope}.unlimited")
    return I18n.t("#{scope}.no_expiry", sessions:) unless expires?
    return I18n.t("#{scope}.same_day", sessions:) if same_day?

    I18n.t("#{scope}.#{limited_sessions? ? "to_use_within" : "during"}", sessions:, duration: I18n.t("#{scope}.units.#{duration_unit}", count: duration_value))
  end

  private

  # L'ancienne colonne `duration` suit, encore lue par l'ancienne version du site pendant un déploiement :
  # la formule d'origine la plus proche.
  def match_terms_and_duration
    self.duration_unit = nil unless duration_value?
    return unless duration_value? || sessions_count?

    closest = preset
    closest ||= "pack10" if limited_sessions?
    closest ||= length_in_days < 365 ? "trimester" : "annual"
    self[:duration] = closest
  end

  # Ni durée ni nombre de séances : la formule ne finirait jamais.
  def gives_something_limited
    errors.add(:base, :no_terms) unless duration_value? || sessions_count?
  end

  def lendable_is_a_pack
    errors.add(:lendable, :not_a_pack) if lendable? && !pack?
  end
end
