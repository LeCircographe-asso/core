# frozen_string_literal: true

# Une adhésion du catalogue (Basique, Cirque…) et ce qu'elle permet. Ses prix sont des MembershipType :
# un par tarif (Rate) et par version. Le code demande ce qu'elle permet, jamais son nom :
# - opens_training : s'entraîner, avec une cotisation ;
# - visits_training : venir à l'entraînement sans cotisation, en visite (un parent, un curieux) ;
# - sold_at_events : proposée à l'accueil d'un événement ;
# - rank : on passe d'une adhésion à une autre seulement vers un rang supérieur.
class MembershipCategory < ApplicationRecord
  DEFAULTS = {
    "basic" => { name: "Basique", description: "Accès de base à l'association", opens_training: false, visits_training: true, sold_at_events: true, rank: 0 },
    "circus" => { name: "Cirque", description: "Accès aux entraînements, donne droit aux cotisations", opens_training: true, visits_training: false, sold_at_events: false, rank: 10 },
    "event" => { name: "Événement", description: "Pour un événement particulier", opens_training: false, visits_training: false, sold_at_events: false, rank: 0 }
  }.freeze
  # Ce que l'admin choisit, à la place de deux cases qui pourraient se contredire.
  TRAINING_ACCESSES = %w[none visit open].freeze

  include CatalogueDefault

  has_many :membership_types, dependent: :restrict_with_error
  has_many :memberships, through: :membership_types
  has_many :group_offers, dependent: :restrict_with_error

  validates :visits_training, absence: true, if: :opens_training?
  validates :rank, inclusion: { in: 0..100 }
  validate :training_access_kept, on: :update

  # Au catalogue : avec au moins un prix, en vente ou non.
  scope :priced, -> { where(id: MembershipType.select(:membership_category_id)) }

  # « Cirque », ou « Cirque ou Aérien » : les adhésions qui donnent droit aux cotisations.
  def self.training_names
    names = where(opens_training: true).ordered.pluck(:name).presence || [ for_key(:circus).name ]
    connector = I18n.t("membership_categories.or")
    names.to_sentence(two_words_connector: connector, last_word_connector: connector)
  end

  def training_access
    return "open" if opens_training?

    visits_training? ? "visit" : "none"
  end

  def training_access=(value)
    self.opens_training = value == "open"
    self.visits_training = value == "visit"
  end

  # Les prix déjà créés (et les adhésions vendues, leur numéro en C ou U) reposent dessus.
  def training_access_locked?
    in_use?
  end

  # Valeur gardée dans l'ancienne colonne membership_types.category, encore lue par les exports : une
  # adhésion ajoutée par un admin y compte selon qu'elle ouvre ou non les entraînements.
  def legacy_category
    return key if DEFAULTS.key?(key)

    opens_training? ? "circus" : "basic"
  end

  # Nom ou description changés par un admin : la page Adhérer montre les siens, plus ceux des traductions.
  def original_texts?
    DEFAULTS.key?(key) && { name:, description: } == DEFAULTS[key].slice(:name, :description)
  end

  def in_use?
    persisted? && membership_types.exists?
  end

  private

  def training_access_kept
    return unless (opens_training_changed? || visits_training_changed?) && training_access_locked?

    errors.add(:training_access, :locked)
  end
end
