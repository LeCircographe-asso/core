# frozen_string_literal: true

class ContributionFormula < ApplicationRecord
  include RateKindable
  include Priceable
  include Humanizable
  include Versionable

  # La règle : une adhésion Cirque, quel que soit son tarif ou sa version. La ligne du catalogue gardée
  # ici ne sert qu'à dire « Cirque » : ne jamais filtrer sur elle, mais passer par for_circus_members.
  belongs_to :membership_type
  has_many :contributions, dependent: :restrict_with_error
  has_many :price_change_logs, as: :loggable, dependent: :destroy
  belongs_to :created_by_user, class_name: "User", optional: true

  validates :name, presence: true, uniqueness: { scope: :version }
  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :version, presence: true, numericality: { greater_than: 0 }
  validates :effective_from, presence: true

  before_validation :attach_to_circus_membership, on: :create

  # Le nom s'affiche dans « Activité récente ».
  after_update_commit -> { BroadcastsRecentActivity.signal }, if: :saved_change_to_name?

  enum :duration, {
    day: 0,
    trimester: 1,
    annual: 2,
    pack10: 3
  }
  # Après l'enum : le module complète `duration=`.
  include ContributionTerms

  def for_circus_members?
    membership_type.opens_training?
  end

  # Un nom déjà utilisé par une formule archivée reprend sa suite de versions.
  def continue_archived_versions
    self.version = same_name_versions.maximum(:version).to_i + 1 unless same_name_versions.current_versions.exists?
  end

  scope :for_circus_members, -> { joins(:membership_type).merge(MembershipType.opening_training) }
  scope :by_price, -> { order(:price_cents) }

  private

  def attach_to_circus_membership
    self.membership_type ||= MembershipType.opening_training.current_versions.order(:id).first
  end

  def purchases = contributions

  def newer_version_message
    "Une version plus récente de cette formule est déjà active"
  end
end
