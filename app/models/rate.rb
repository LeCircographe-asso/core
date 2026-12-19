# frozen_string_literal: true

# Un tarif (Plein, Réduit, Famille…), commun aux adhésions et aux cotisations. `requires_reason` : la
# personne doit y avoir droit, avec un motif enregistré sur sa fiche (Person#declare_reduced_rate!).
class Rate < ApplicationRecord
  DEFAULTS = {
    "standard" => { name: "Plein", requires_reason: false, rank: 0 },
    "reduced" => { name: "Réduit", requires_reason: true, rank: 10 }
  }.freeze

  include CatalogueDefault

  has_many :membership_types, dependent: :restrict_with_error
  has_many :contribution_formulas, dependent: :restrict_with_error

  validate :reason_rule_kept, on: :update

  # Le tarif de base : il n'a pas besoin d'être nommé à côté d'un prix.
  def standard?
    key == "standard"
  end

  # Ordre du site public : le tarif de base d'abord, puis l'ordre d'affichage réglé par un admin.
  def public_order
    [ standard? ? 0 : 1, rank, id ]
  end

  def reason_rule_locked?
    key.present? || in_use?
  end

  # Valeur gardée dans l'ancienne colonne rate_kind.
  def legacy_kind
    return key if DEFAULTS.key?(key)

    requires_reason? ? "reduced" : "standard"
  end

  def in_use?
    persisted? && (membership_types.exists? || contribution_formulas.exists?)
  end

  private

  def reason_rule_kept
    errors.add(:requires_reason, :locked) if requires_reason_changed? && reason_rule_locked?
  end
end
