# frozen_string_literal: true

# Une ligne du fichier importé : donnée d'origine (`data`, clés de Imports::MemberRow::COLUMNS), résultat
# et, pour un conflit, l'arbitrage de l'admin (Imports::ConflictResolution).
class ImportRow < ApplicationRecord
  belongs_to :import_run
  belongs_to :person, optional: true
  belongs_to :resolved_by_user, class_name: "User", optional: true

  enum :status, {
    created: 0,     # fiche + adhésion créées
    duplicate: 1,   # déjà en base (même personne, même numéro) : rien à faire
    conflict: 2,    # touche une fiche existante : à arbitrer
    error: 3,       # rejetée (donnée invalide) : à corriger dans le fichier source
    created_without_contact: 4, # arbitrage : créée sans l'email / le téléphone en collision
    attached: 5,    # arbitrage : adhésion ajoutée à une fiche existante
    ignored: 6,     # arbitrage : laissée de côté
    renewed: 7      # même personne, numéro d'une autre année : adhésion ajoutée à sa fiche
  }

  # Les trois résultats montrés à l'admin : ajouté, déjà connu (rien d'écrit), à traiter.
  ADDED = %w[created renewed attached created_without_contact].freeze
  KNOWN = %w[duplicate ignored].freeze
  REJECTED = %w[conflict error].freeze
  OUTCOMES = { "rejected" => REJECTED, "added" => ADDED, "known" => KNOWN }.freeze

  scope :rejected, -> { where(status: REJECTED) }

  # Une ligne corrigée ou arbitrée change le total de l'import dans « Activité récente ». Pas à la création :
  # l'import signale lui-même sa fin.
  after_update_commit -> { BroadcastsRecentActivity.signal }, if: :saved_change_to_status?

  def rejected? = status.in?(REJECTED)

  def display_name
    [ data["first_name"], data["last_name"] ].compact_blank.join(" ").presence || "?"
  end

  def conflicting_people
    Person.where(id: conflicting_person_ids)
  end
end
