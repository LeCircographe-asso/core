# frozen_string_literal: true

# Un tarif (Plein, Réduit…), commun aux adhésions et aux cotisations. `requires_reason` : la personne doit
# y avoir droit, avec un motif enregistré sur sa fiche (Person#declare_reduced_rate!).
class Rate < ApplicationRecord
  DEFAULTS = {
    "standard" => { name: "Plein", requires_reason: false, rank: 0 },
    "reduced" => { name: "Réduit", requires_reason: true, rank: 10 }
  }.freeze

  include CatalogueDefault

  has_many :membership_types, dependent: :restrict_with_error
  has_many :contribution_formulas, dependent: :restrict_with_error

  # Valeur gardée dans l'ancienne colonne rate_kind.
  def legacy_kind
    return key if DEFAULTS.key?(key)

    requires_reason? ? "reduced" : "standard"
  end
end
