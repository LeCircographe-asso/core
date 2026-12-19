# frozen_string_literal: true

class Contribution < ApplicationRecord
  include Statusable
  include Dateable
  include BroadcastsDashboardStats
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[status person_id contribution_formula_id]

  # Passages de formule possibles : toujours vers une formule plus longue.
  UPGRADES = { "pack10" => %w[trimester annual], "trimester" => %w[annual] }.freeze

  belongs_to :person
  belongs_to :contribution_formula

  validates :sessions_remaining, presence: true, numericality: { greater_than_or_equal_to: 0 }, if: :has_session_limit?
  validates :status, presence: true
  validates :purchased_at, presence: true
  validates :expires_at, presence: true, unless: :is_pack10?

  validate :sessions_remaining_validation
  validate :day_pass_single_use_validation
  validate :day_pass_expiration_validation

  # One after_commit for every case: after_create_commit / after_update_commit / after_destroy_commit
  # with the same method name keep only the last one declared, so a new record was never broadcast.
  after_commit :broadcast_profile_tiles, on: %i[create update],
                                         if: -> { previously_new_record? || saved_change_to_status? || saved_change_to_sessions_remaining? }

  enum :status, {
    inactive: 0,
    active: 1,
    expired: 2,
    consumed: 3,
    suspended: 4
  }

  before_create :set_initial_values

  def can_use?
    return false unless active?

    return false if has_session_limit? && !(sessions_remaining.present? && sessions_remaining.positive?)

    return false if expired? && !is_pack10?

    return false unless person.current_membership&.membership_type&.circus?

    true
  end

  # `attendee`: someone else when a Pack10 is lent.
  def use_session!(attendee = person)
    return false unless attendee == person ? can_use? : lendable_to?(attendee)

    if has_session_limit?
      self.sessions_remaining -= 1

      self.status = :consumed if sessions_remaining.zero?
    end

    save!
  end

  # Un Pack10 peut couvrir la présence d'une autre personne (prêt de carnet) :
  # la condition d'adhésion Cirque porte alors sur le bénéficiaire, pas sur le
  # propriétaire du carnet (contrairement à #can_use?).
  def lendable_to?(recipient)
    is_pack10? && active? && sessions_remaining.to_i.positive? && recipient.can_buy_contribution_formulas?
  end

  def upgradable_to?(formula)
    UPGRADES.fetch(contribution_formula.duration, []).include?(formula.duration)
  end

  def refund_session!
    return true unless has_session_limit?

    max_sessions = contribution_formula.sessions_count
    max_sessions ||= is_pack10? ? 10 : 1

    self.sessions_remaining ||= 0
    self.sessions_remaining = [ sessions_remaining + 1, max_sessions ].min
    # Only an exhausted contribution opens again: a suspended or cancelled one stays stopped.
    self.status = :active if consumed? && sessions_remaining.positive?
    save!
  end

  # In-memory counterpart of the `currently_active` scope: valid until the end
  # of the expiration day.
  def currently_active?(today = Date.current)
    active? && (expires_at.nil? || expires_at.to_date >= today)
  end

  def expired?
    return false if is_pack10?

    return Time.current > expires_at.end_of_day if contribution_formula.duration == "day"

    Date.current > expires_at.to_date
  end

  def is_pack10?
    contribution_formula.duration == "pack10"
  end

  def has_session_limit?
    is_pack10? || contribution_formula.duration == "day"
  end

  def remaining_entries
    sessions_remaining
  end

  scope :expired_by_date, -> { where(expires_at: ...Time.current.beginning_of_day) }
  scope :not_expired_by_date, -> { where("expires_at IS NULL OR expires_at >= ?", Time.current.beginning_of_day) }
  scope :with_expiration, -> { where.not(expires_at: nil) }
  scope :without_expiration, -> { where(expires_at: nil) }

  scope :active, -> { where(status: :active) }
  scope :expired, -> { where(status: :expired) }

  # `status: :active` seul ne suffit pas : rien ne repasse une cotisation en
  # `expired` quand sa date passe (pas de job — voir `expired?`). Utiliser ce
  # scope partout où l'intention est « valable maintenant », par opposition à
  # « colonne status posée à active ».
  scope :currently_active, -> { active.not_expired_by_date }
  scope :consumed, -> { where(status: :consumed) }
  scope :suspended, -> { where(status: :suspended) }

  scope :usable, lambda {
    active
      .where("expires_at IS NULL OR expires_at >= ?", Time.current.beginning_of_day)
      .where("sessions_remaining IS NULL OR sessions_remaining > 0")
  }

  # Carnets qui peuvent servir à quelqu'un d'autre (voir #lendable_to?).
  scope :lendable, -> { pack10.usable }
  scope :pack10, -> { joins(:contribution_formula).where(contribution_formulas: { duration: "pack10" }) }

  # Pack 10 mis de côté par un passage à une formule plus longue, une fois celle-ci terminée
  # (SuspendedPacksReturnJob). Un carnet dont le paiement est annulé n'est pas rendu.
  def self.suspended_packs_to_return
    covered = currently_active.joins(:contribution_formula).where.not(contribution_formulas: { duration: "pack10" })
    cancelled = PaymentLine.contributions.joins(:payment).merge(Payment.cancel)

    suspended.pack10.where.not(person_id: covered.select(:person_id)).where.not(id: cancelled.select(:item_id))
  end

  def suspend!(reason:)
    update!(status: :suspended, suspended_at: Time.current, suspended_reason: reason)
  end

  def reactivate!
    update!(status: :active, suspended_at: nil, suspended_reason: nil) if suspended?
  end

  def suspended?
    status == "suspended"
  end

  private

  def broadcast_profile_tiles
    broadcast_replace_to(
      person,
      target: "membership-status-#{person_id}",
      partial: "shared/membership_status_tiles",
      locals: { person: person.reload }
    )
    broadcast_dashboard_stats
  rescue => e
    Rails.logger.warn("[Contribution] broadcast skipped: #{e.message}")
  end

  def sessions_remaining_validation
    if contribution_formula&.duration.in?(%w[trimester annual])
      errors.add(:sessions_remaining, "doit être vide pour les cotisations illimitées") if sessions_remaining.present?
    elsif has_session_limit?
      errors.add(:sessions_remaining, "doit être présent et positif pour les Pack 10 et les Journées") if sessions_remaining.blank? || sessions_remaining.negative?
    end
  end

  def day_pass_single_use_validation
    return unless contribution_formula&.duration == "day"
    return if sessions_remaining.in?([ 0, 1 ])

    errors.add(:sessions_remaining, "doit être 1 avant utilisation puis 0 après utilisation pour une cotisation journée")
  end

  def day_pass_expiration_validation
    return unless contribution_formula&.duration == "day"
    return if expires_at.blank? || purchased_at.blank?

    expected_expiration = purchased_at.end_of_day
    return if expires_at.to_i == expected_expiration.to_i

    errors.add(:expires_at, "doit être la fin du jour d'achat pour une cotisation journée")
  end

  def set_initial_values
    self.purchased_at ||= Time.current
    self.status ||= :active
  end
end
