# frozen_string_literal: true

class Membership < ApplicationRecord
  EXPIRING_WINDOW = 30.days

  include Statusable
  include Dateable
  include BroadcastsDashboardStats
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[status person_id membership_type_id]

  # Relations — voir docs/domain_model.md.
  belongs_to :person
  belongs_to :membership_type
  # Validations
  validates :started_at, presence: true
  validates :ended_at, presence: true
  validates :status, presence: true

  # One after_commit for every case: after_create_commit / after_update_commit / after_destroy_commit
  # with the same method name keep only the last one declared, so a new record was never broadcast.
  after_commit :broadcast_profile_tiles, on: %i[create update destroy], if: lambda {
    previously_new_record? || destroyed? || saved_change_to_status? || saved_change_to_ended_at? || saved_change_to_started_at?
  }

  # Statuts — voir docs/glossary.md.
  enum :status, {
    pending: 0,
    inactive: 1,
    active: 2,
    expired: 3
  }

  # Validations personnalisées
  validate :end_date_after_start_date
  validate :no_overlapping_active_memberships, on: :create, unless: :skip_overlap_validation

  # Attribut pour skip validation dans certains cas (upgrades, tests)
  attr_accessor :skip_overlap_validation

  # Status methods from Statusable module
  # expired? checks status == "expired"
  # expired_by_date? checks if ended_at is in the past

  # In-memory counterpart of `active.current`.
  def currently_valid?(today = Date.current)
    active? && started_at <= today && ended_at >= today
  end

  def expired_by_date?
    Date.current > ended_at
  end

  # En cours mais se termine dans la fenêtre de relance (cf. MembershipExpirationReminderJob).
  def expiring_soon?(today = Date.current)
    currently_valid?(today) && ended_at <= today + EXPIRING_WINDOW
  end

  def can_upgrade_to?(membership_type)
    return false if membership_type == self.membership_type

    # Vers un rang supérieur (Basique → Cirque), ou d'un tarif à l'autre entre adhésions qui ouvrent les entraînements.
    membership_type.outranks?(self.membership_type) || (opens_training? && membership_type.opens_training?)
  end

  delegate :opens_training?, to: :membership_type

  def upgrade_to!(new_membership_type, started_at = Date.current)
    # Vérifier qu'on peut faire l'upgrade
    raise "Cannot upgrade to this membership type" unless can_upgrade_to?(new_membership_type)

    # Préserver la date de première adhésion
    first_joined = first_joined_at || started_at

    # Perform upgrade in transaction for atomicity
    transaction do
      # 1. Mark current membership as inactive FIRST
      update!(status: :inactive)

      # 2. Create new membership (won't overlap since old one is now inactive)
      new_membership = person.memberships.create!(
        membership_type: new_membership_type,
        started_at: started_at,
        ended_at: started_at + 1.year,
        status: :active,
        first_joined_at: first_joined
      )

      new_membership
    end
  end

  # Scopes
  scope :current, -> { where("started_at <= ? AND ended_at >= ?", Date.current, Date.current) }
  # Adhésion en cours : statut actif ET dates couvrant aujourd'hui. Le statut seul ne suffit pas :
  # aucun job ne repasse une adhésion à `expired` quand sa date de fin est dépassée.
  scope :ongoing, -> { active.current }
  # The reminder is due: ends within the window, never reminded, and not renewed since.
  scope :expiration_reminder_due, lambda { |today = Date.current|
    active.where(ended_at: today..(today + EXPIRING_WINDOW), expiration_reminder_sent_at: nil)
          .where("NOT EXISTS (SELECT 1 FROM memberships renewals WHERE renewals.person_id = memberships.person_id " \
                 "AND renewals.status = ? AND renewals.started_at > memberships.ended_at)", statuses[:active])
  }
  scope :active, -> { where(status: :active) }
  scope :expired, -> { where(status: :expired) }
  scope :expired_by_date, -> { where(ended_at: ...Date.current) }
  scope :inactive, -> { where(status: :inactive) }
  # Aucun paiement, pas même annulé : l'import ou une saisie à la main ne savait pas combien ni comment.
  scope :without_payment, -> { where.not(status: :pending).where.not(id: PaymentLine.where(item_type: "Membership").select(:item_id)) }
  scope :opening_training, -> { joins(:membership_type).merge(MembershipType.opening_training) }

  scope :in_category, ->(category_id) { joins(:membership_type).where(membership_types: { membership_category_id: category_id }) }

  # Adhésions en cours, en une requête : { active:, by_category: [[catégorie, nombre]] }, dans l'ordre du catalogue.
  # Une seule adhésion en cours par personne, donc active = nombre d'adhérents.
  def self.ongoing_counts
    counts = ongoing.joins(:membership_type).group("membership_types.membership_category_id").count
    { active: counts.values.sum, by_category: MembershipCategory.priced.ordered.map { |category| [ category, counts.fetch(category.id, 0) ] } }
  end

  private

  # The person may be gone by the time of the commit (People::Purger deletes the memberships, then the
  # person, in one transaction): no profile left to refresh, but the dashboard still has to.
  def broadcast_profile_tiles
    if (current_person = Person.find_by(id: person_id))
      broadcast_replace_to(
        current_person,
        target: "membership-status-#{person_id}",
        partial: "shared/member_card",
        locals: { person: current_person }
      )
    end
    broadcast_dashboard_stats
  rescue => e
    Rails.logger.warn("[Membership] broadcast skipped: #{e.message}")
  end

  def end_date_after_start_date
    return unless started_at && ended_at

    errors.add(:ended_at, "must be after start date") if ended_at <= started_at
  end

  # Règle métier : pas deux adhésions *actives* en même temps. Une adhésion passée (expirée, reprise
  # d'historique) peut chevaucher l'adhésion en cours.
  def no_overlapping_active_memberships
    return unless active? && person && started_at && ended_at

    overlapping = person.memberships.active.where.not(id: id)
                        .where("started_at <= ? AND ended_at >= ?", ended_at, started_at)

    errors.add(:base, "Person already has an active membership during this period") if overlapping.exists?
  end
end
