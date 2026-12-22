# frozen_string_literal: true

class Contribution < ApplicationRecord
  include Statusable
  include Dateable
  include BroadcastsDashboardStats
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[status person_id contribution_formula_id]

  belongs_to :person
  belongs_to :contribution_formula

  delegate :pack?, :upgradable_to?, to: :contribution_formula

  validates :sessions_remaining, presence: true, numericality: { greater_than_or_equal_to: 0 }, if: :has_session_limit?
  validates :status, presence: true
  validates :purchased_at, presence: true
  validates :expires_at, presence: true, if: -> { contribution_formula&.expires? }
  # A formula without a duration (the Pack 10) never expires: its contributions carry no end date, so that
  # `expired?`, `currently_active` and `usable` cannot disagree. An end date typed or imported is dropped.
  before_validation -> { self.expires_at = nil }, if: -> { contribution_formula && !contribution_formula.expires? }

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

    return false if expired?

    return false unless person.can_buy_contribution_formulas?

    true
  end

  # `attendee`: someone else when a pack is lent.
  def use_session!(attendee = person)
    return false unless attendee == person ? can_use? : lendable_to?(attendee)

    if has_session_limit?
      self.sessions_remaining -= 1

      self.status = :consumed if sessions_remaining.zero?
    end

    save!
  end

  # Un carnet prêtable peut couvrir la présence d'une autre personne (prêt de carnet) :
  # la condition d'adhésion Cirque porte alors sur le bénéficiaire, pas sur le
  # propriétaire du carnet (contrairement à #can_use?).
  def lendable_to?(recipient)
    contribution_formula.lendable? && active? && !expired? && sessions_remaining.to_i.positive? && recipient.can_buy_contribution_formulas?
  end

  def refund_session!
    return true unless has_session_limit?

    self.sessions_remaining ||= 0
    self.sessions_remaining = [ sessions_remaining + 1, contribution_formula.sessions_count ].min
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
    return false unless contribution_formula.expires?

    Date.current > expires_at.to_date
  end

  def has_session_limit?
    contribution_formula.present? && contribution_formula.limited_sessions?
  end

  def remaining_entries
    sessions_remaining
  end

  scope :expired_by_date, -> { where(expires_at: ...Time.current.beginning_of_day) }
  scope :not_expired_by_date, -> { where("expires_at IS NULL OR expires_at >= ?", Time.current.beginning_of_day) }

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
  scope :lendable, -> { joins(:contribution_formula).where(contribution_formulas: { lendable: true }).usable }
  scope :packs, -> { joins(:contribution_formula).merge(ContributionFormula.packs) }

  # Carnets mis de côté par un passage à une formule plus longue, une fois celle-ci terminée
  # (SuspendedPacksReturnJob). Un carnet dont le paiement est annulé n'est pas rendu.
  def self.suspended_packs_to_return
    covered = currently_active.joins(:contribution_formula).merge(ContributionFormula.not_packs)

    packs_set_aside.where.not(person_id: covered.select(:person_id))
  end

  # Carnets en pause qui seront rendus : ni périmés, ni payés par un paiement annulé.
  def self.packs_set_aside
    cancelled = PaymentLine.contributions.joins(:payment).merge(Payment.cancel)

    suspended.packs.not_expired_by_date.where.not(id: cancelled.select(:item_id))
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
      partial: "shared/member_card",
      locals: { person: person.reload }
    )
    broadcast_dashboard_stats
  rescue => e
    Rails.logger.warn("[Contribution] broadcast skipped: #{e.message}")
  end

  def sessions_remaining_validation
    return if contribution_formula.nil?

    if has_session_limit?
      errors.add(:sessions_remaining, "doit être présent et positif pour les cotisations à séances") if sessions_remaining.blank? || sessions_remaining.negative?
    elsif sessions_remaining.present?
      errors.add(:sessions_remaining, "doit être vide pour les cotisations illimitées")
    end
  end

  def day_pass_single_use_validation
    return unless day_pass?
    return if sessions_remaining.in?([ 0, 1 ])

    errors.add(:sessions_remaining, "doit être 1 avant utilisation puis 0 après utilisation pour une cotisation journée")
  end

  def day_pass_expiration_validation
    return unless day_pass?
    return if expires_at.blank? || purchased_at.blank?

    expected_expiration = purchased_at.end_of_day
    return if expires_at.to_i == expected_expiration.to_i

    errors.add(:expires_at, "doit être la fin du jour d'achat pour une cotisation journée")
  end

  # Une séance, le jour même.
  def day_pass?
    contribution_formula.present? && contribution_formula.single_session? && contribution_formula.same_day?
  end

  def set_initial_values
    self.purchased_at ||= Time.current
    self.status ||= :active
  end
end
