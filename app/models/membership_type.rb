# frozen_string_literal: true

class MembershipType < ApplicationRecord
  include RateKindable
  include Priceable
  include Humanizable
  include Versionable
  include Categorizable

  # Relations
  belongs_to :membership_category, optional: true
  has_many :memberships, dependent: :restrict_with_error
  has_many :contribution_formulas, dependent: :restrict_with_error
  has_many :price_change_logs, as: :loggable, dependent: :destroy
  belongs_to :created_by_user, class_name: "User", optional: true

  before_validation :match_membership_category

  # Validations
  validates :name, presence: true, uniqueness: { scope: :version }
  validates :category, presence: true
  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :version, presence: true, numericality: { greater_than: 0 }
  validates :effective_from, presence: true

  # Le nom s'affiche dans « Activité récente ».
  after_update_commit -> { BroadcastsRecentActivity.signal }, if: :saved_change_to_name?

  # Catégories — voir docs/glossary.md.
  enum :category, {
    basic: 0,
    circus: 1,
    event: 2
  }

  delegate :opens_training?, :visits_training?, :sold_at_events?, to: :membership_category

  # Passage permis d'une adhésion à l'autre : seulement vers un rang supérieur (Basique → Cirque).
  def outranks?(other)
    membership_category.rank > other.membership_category.rank
  end

  # Lettre du numéro d'adhérent (MemberNumbers) : C si l'adhésion ouvre les entraînements, sinon U.
  def number_type
    opens_training? ? "CIRQUE" : "BASIQUE"
  end

  # La pratique demande de pouvoir joindre un responsable (voir People::MembershipRequirements).
  def minors_need_emergency_contact?
    opens_training?
  end

  # Scopes
  scope :opening_training, -> { joins(:membership_category).where(membership_categories: { opens_training: true }) }
  # Vendu à l'accueil d'un événement : l'adhésion simple, sans la pratique.
  scope :sold_at_events, -> { joins(:membership_category).where(membership_categories: { sold_at_events: true }) }
  scope :by_price, -> { order(:price_cents) }
  scope :active, -> { joins(:memberships).distinct }

  def self.available_for(person)
    current_versions.at_rates_for(person)
  end

  private

  # membership_category fait foi ; l'ancienne colonne category suit. Une ligne créée avec category seule
  # (seeds, formulaire actuel) trouve sa catégorie.
  def match_membership_category
    if membership_category.nil? || (category_changed? && !membership_category_id_changed? && !membership_category.new_record?)
      self.membership_category = MembershipCategory.for_key(category)
    else
      self.category = membership_category.legacy_category
    end
  end

  def purchases = memberships

  def newer_version_message
    "Une version plus récente de ce type d'adhésion est déjà active"
  end
end
