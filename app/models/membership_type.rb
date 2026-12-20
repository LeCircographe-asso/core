# frozen_string_literal: true

class MembershipType < ApplicationRecord
  include RateKindable
  include Priceable
  include Humanizable
  include Versionable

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

  # Saisi depuis la page « Tarifs » : une adhésion n'a qu'un prix en vigueur par tarif, sinon lequel vendre ?
  validates :membership_category, :rate, presence: true, on: :catalogue
  validate :only_price_at_this_rate, on: :catalogue

  # « Adhésion Cirque », « Adhésion Cirque - Famille ». Un nom déjà utilisé (prix archivé) reprend sa suite de versions.
  def name_from_catalogue
    return unless membership_category && rate

    base = I18n.t("membership_categories.membership_name", category: membership_category.name)
    self.name = rate.standard? ? base : "#{base} - #{rate.name}"
    self.version = self.class.where(name: name).maximum(:version).to_i + 1
  end

  # Passage permis d'une adhésion à l'autre : seulement vers un rang supérieur (Basique → Cirque).
  def outranks?(other)
    membership_category.rank > other.membership_category.rank
  end

  # Lettre du numéro d'adhérent (MemberNumbers) : C si l'adhésion ouvre les entraînements, sinon U.
  def number_type
    opens_training? ? "CIRQUE" : "BASIQUE"
  end

  # La pratique demande de connaître l'âge et de pouvoir joindre un responsable (voir
  # People::MembershipRequirements). L'adhésion simple se contente du nom et du prénom.
  def needs_birth_date?
    opens_training?
  end

  def minors_need_emergency_contact?
    opens_training?
  end

  # Scopes
  scope :opening_training, -> { joins(:membership_category).where(membership_categories: { opens_training: true }) }
  # Vendu à l'accueil d'un événement : l'adhésion simple, sans la pratique.
  scope :sold_at_events, -> { joins(:membership_category).where(membership_categories: { sold_at_events: true }) }
  scope :by_price, -> { order(:price_cents) }
  scope :active, -> { joins(:memberships).distinct }

  # Le nom vient du catalogue : un admin peut le changer.
  def self.category_name(key)
    MembershipCategory.for_key(key).name
  end

  def category_humanized
    membership_category.name
  end

  def self.available_for(person)
    current_versions.at_rates_for(person)
  end

  private

  def only_price_at_this_rate
    return unless membership_category && rate

    errors.add(:rate, :taken_for_category) if competing_versions.current_versions.where.not(id: id).exists?
  end

  # Même adhésion au même tarif, quel que soit le nom donné au prix.
  def competing_versions
    same_name_versions.or(self.class.where(membership_category: membership_category, rate: rate))
  end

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
    "Cette adhésion a déjà un prix en vigueur à ce tarif"
  end
end
