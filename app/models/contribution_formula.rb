# frozen_string_literal: true

class ContributionFormula < ApplicationRecord
  include RateKindable
  include Priceable
  include Humanizable
  include Versionable
  include ContributionTerms

  # La règle : toute adhésion qui ouvre les entraînements donne droit à toutes les formules
  # (Person#can_buy_contribution_formulas?).
  has_many :contributions, dependent: :restrict_with_error
  has_many :price_change_logs, as: :loggable, dependent: :destroy
  belongs_to :created_by_user, class_name: "User", optional: true

  validates :name, presence: true, uniqueness: { scope: :version }
  validates :price_cents, presence: true, numericality: { greater_than: 0 }
  validates :version, presence: true, numericality: { greater_than: 0 }
  validates :effective_from, presence: true

  # Le nom s'affiche dans « Activité récente ».
  after_update_commit -> { BroadcastsRecentActivity.signal }, if: :saved_change_to_name?

  scope :by_price, -> { order(:price_cents) }

  private

  def purchases = contributions

  def newer_version_message
    "Une version plus récente de cette formule est déjà active"
  end
end
