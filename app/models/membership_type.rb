# frozen_string_literal: true

class MembershipType < ApplicationRecord
  include RateKindable
  include Priceable
  include Humanizable
  include Versionable
  include Categorizable

  # Relations
  has_many :memberships, dependent: :restrict_with_error
  has_many :contribution_formulas, dependent: :restrict_with_error
  has_many :price_change_logs, as: :loggable, dependent: :destroy
  belongs_to :created_by_user, class_name: "User", optional: true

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

  # Méthodes
  def circus?
    category == "circus"
  end

  # La pratique demande de pouvoir joindre un responsable (voir People::MembershipRequirements).
  def minors_need_emergency_contact?
    circus?
  end

  def basic?
    category == "basic"
  end
  # (price_euros, category_display_name, current_version? maintenant dans les modules)

  # Scopes
  scope :circus_types, -> { where(category: :circus) }
  scope :basic_types, -> { where(category: :basic) }
  # Vendu à l'accueil d'un événement : l'adhésion simple, sans la pratique.
  scope :sold_at_events, -> { basic_types }
  scope :by_price, -> { order(:price_cents) }
  scope :active, -> { joins(:memberships).distinct }

  def self.available_for(person)
    current_versions.for_rate_kinds(person.allowed_rate_kinds)
  end

  private

  def purchases = memberships

  def newer_version_message
    "Une version plus récente de ce type d'adhésion est déjà active"
  end
end
