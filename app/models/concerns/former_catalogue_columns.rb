# frozen_string_literal: true

# Anciennes colonnes du catalogue : membership_types.category et rate_kind ; contribution_formulas.rate_kind,
# duration et membership_type_id. Plus rien ne les lit. Elles restent remplies pour que la version précédente
# du site tourne encore pendant un déploiement ou après un retour arrière. À supprimer, avec ce fichier, dans
# la version suivante (docs/development/testing.md, « Migrations »).
module FormerCatalogueColumns
  extend ActiveSupport::Concern

  CATEGORIES = { "basic" => 0, "circus" => 1, "event" => 2 }.freeze
  DURATIONS = { "day" => 0, "trimester" => 1, "annual" => 2, "pack10" => 3 }.freeze

  included do
    before_validation :fill_former_columns
  end

  private

  def fill_former_columns
    self[:rate_kind] = former_rate_kind if rate
    self[:category] = former_category if is_a?(MembershipType) && membership_category
    self[:duration] = former_duration if is_a?(ContributionFormula)
  end

  def former_rate_kind
    rate.standard? || !rate.requires_reason? ? "standard" : "reduced"
  end

  # Une adhésion ajoutée par un admin compte selon qu'elle ouvre ou non les entraînements.
  def former_category
    CATEGORIES.fetch(membership_category.key) { CATEGORIES.fetch(opens_training? ? "circus" : "basic") }
  end

  # La formule d'origine la plus proche.
  def former_duration
    closest = preset
    closest ||= "pack10" if limited_sessions?
    closest ||= length_in_days < 365 ? "trimester" : "annual"
    DURATIONS.fetch(closest)
  end
end
