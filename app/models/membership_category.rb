# frozen_string_literal: true

# Une adhésion du catalogue (Basique, Cirque…) et ce qu'elle permet. Ses prix sont des MembershipType :
# un par tarif (Rate) et par version. Le code demande ce qu'elle permet, jamais son nom.
class MembershipCategory < ApplicationRecord
  DEFAULTS = {
    "basic" => { name: "Basique", opens_training: false, sold_at_events: true, rank: 0 },
    "circus" => { name: "Cirque", opens_training: true, sold_at_events: false, rank: 10 },
    "event" => { name: "Événement", opens_training: false, sold_at_events: false, rank: 0 }
  }.freeze

  include CatalogueDefault

  has_many :membership_types, dependent: :restrict_with_error

  # Valeur gardée dans l'ancienne colonne membership_types.category, encore lue par les statistiques et
  # les exports : une adhésion ajoutée par un admin y compte selon qu'elle ouvre ou non les entraînements.
  def legacy_category
    return key if DEFAULTS.key?(key)

    opens_training? ? "circus" : "basic"
  end
end
