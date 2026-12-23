# frozen_string_literal: true

class Person < ApplicationRecord
  include PersonPaymentReporting

  # Legacy column nothing reads (audit #895): hidden from the model first, dropped in a later migration.
  self.ignored_columns += %w[newsletter_unsubscribe_token]
  include BroadcastsDashboardStats
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[first_name last_name deleted_at]

  after_create_commit :broadcast_dashboard_stats

  # Permissif sur les séparateurs (espaces, points, tirets, parenthèses, indicatif +)
  # pour rester utilisable à l'international, mais rejette les lettres.
  PHONE_FORMAT = /\A[+]?[\d\s.\-()]{6,20}\z/

  REDUCED_RATE_REASONS = [
    "RSA",
    "Mineur",
    "Situation Handicap",
    "Étudiant",
    "Autre"
  ].freeze

  has_one :user, dependent: :restrict_with_error
  has_many :memberships, dependent: :restrict_with_error
  has_many :payments, dependent: :restrict_with_error
  has_many :attendances, dependent: :destroy
  has_many :contributions, dependent: :destroy
  has_many :member_number_histories, dependent: :destroy
  has_many :contact_messages, dependent: :nullify
  has_one :newsletter_subscriber, dependent: :destroy

  # Au-delà, c'est une faute de frappe (année du jour, « 0198 »), pas un adhérent.
  PLAUSIBLE_AGES = 3..100
  # Nobody is older: a wrong century, whatever the screen.
  MAX_AGE = 120
  MAX_NAME_LENGTH = 100

  before_save :compute_minor_status

  # Length, email format and birth date are checked when they change: an older record stays editable.
  validates :first_name, presence: true, length: { maximum: MAX_NAME_LENGTH, if: :first_name_changed? }
  validates :last_name, presence: true, length: { maximum: MAX_NAME_LENGTH, if: :last_name_changed? }
  validates :email, uniqueness: true, allow_blank: true
  validates :email, format: { with: Identity::EmailPolicy::FORMAT }, allow_blank: true, if: :email_changed?
  validates :phone, uniqueness: true, allow_blank: true, format: { with: PHONE_FORMAT, allow_blank: true }
  validates :emergency_contact_phone, format: { with: PHONE_FORMAT, allow_blank: true }
  validates :member_number, uniqueness: true, allow_blank: true
  validate :email_not_used_by_other_user_account
  validate :reduced_rate_consistency
  validate :birth_date_possible, if: :birth_date_changed?

  # Même prénom et même nom, sans tenir compte des accents ni de la casse.
  def self.identity_key(first_name, last_name)
    I18n.transliterate("#{first_name} #{last_name}").downcase.squish
  end

  # Même nom seulement : la même personne ou un homonyme.
  def self.same_name(first_name, last_name)
    key = identity_key(first_name, last_name)
    where(id: PersonNameSearch.matching(key).select(:id)).select { |person| identity_key(person.first_name, person.last_name) == key }
  end

  def full_name
    "#{first_name} #{last_name}"
  end

  def member_number_history
    member_number_histories.order(:assigned_at)
  end

  def current_member_number_history
    member_number_histories.current.first
  end

  def change_member_number(new_membership_type, notes = nil)
    return false if member_number.blank?

    normalized_type = case new_membership_type.to_s.upcase
    when "CIRQUE", "C"
                        "Cirque"
    when "BASIQUE", "U", "BASIC"
                        "Basique"
    else
                        "Basique"
    end

    current_history = current_member_number_history
    current_history&.mark_as_replaced!

    new_number = MemberNumbers.generate(new_membership_type)

    member_number_histories.create!(
      member_number: new_number,
      membership_type: normalized_type,
      year: Date.current.year,
      notes: notes,
      assigned_at: Time.current
    )

    update!(member_number: new_number)

    new_number
  end

  def has_user_account?
    user.present?
  end

  # Uses preloaded memberships when available (list pages) instead of one
  # query per call; same rules as Membership.active.current.
  def current_membership
    return memberships.active.current.first unless memberships.loaded?

    memberships.select(&:currently_valid?).min_by(&:id)
  end

  # Same as contributions.currently_active (ordered by id, like the former
  # `.first` callers relied on), without a query when preloaded.
  def currently_active_contributions
    return contributions.currently_active.order(:id).to_a unless contributions.loaded?

    contributions.select(&:currently_active?).sort_by(&:id)
  end

  # Dernière adhésion la plus récente par date de fin (profil : distinguer « jamais adhéré » / « adhésion terminée »).
  def most_recent_membership
    memberships.order(ended_at: :desc, started_at: :desc).first
  end

  def has_active_membership?
    current_membership.present?
  end

  # :ongoing, :expiring_soon, :expired (a déjà adhéré) ou :none (jamais adhéré).
  def membership_status
    if (membership = current_membership)
      membership.expiring_soon? ? :expiring_soon : :ongoing
    elsif (last = memberships.max_by(&:ended_at))
      # Stopped by the team before its end date: not the same story as a membership that ran out.
      last.inactive? && last.ended_at >= Date.current ? :cancelled : :expired
    else
      :none
    end
  end

  # Today needs a running membership. For a past day, one that covered it is enough, even if it was
  # replaced (upgrade) or has expired since.
  def member_on?(date)
    covering = memberships.where("started_at <= :date AND ended_at >= :date", date: date)
    covering = date < Date.current ? covering.where.not(status: :pending) : covering.active
    covering.exists?
  end

  # A parent or visitor: their membership (Basic) lets them in for the day, without any contribution.
  def basic_visitor?
    current_membership&.membership_type&.visits_training? || false
  end

  def can_buy_contribution_formulas?
    current_membership&.opens_training? || false
  end

  # Ce qu'achète `membership_type` au comptoir (docs/domain/happy_path_flows.md §8) :
  # :new (aucune adhésion en cours), :upgrade (vers une adhésion de rang supérieur : Basique → Cirque, immédiat, plein tarif),
  # :renewal (expire dans les 30 jours : renouvelée à sa date de fin), nil (déjà couverte).
  # Seule règle de vente, pour tous les écrans : voir People::MembershipSale.
  def membership_purchase_kind(membership_type)
    current = current_membership
    return :new unless current
    return :upgrade if membership_type.outranks?(current.membership_type)
    return :renewal if membership_renewal_date

    nil
  end

  # Les cotisations valables aujourd'hui, avec des séances restantes si elles sont comptées.
  def usable_contributions
    contributions.usable.includes(:contribution_formula).order(:id)
  end

  # Ce qu'achète `formula` : :new (aucune cotisation en cours), :upgrade (passage à une formule plus
  # longue, plein tarif), nil (déjà couverte). Seule règle de vente : voir People::ContributionSale.
  # L'adhésion Cirque, qui peut être achetée dans le même passage, est vérifiée à la vente.
  def contribution_purchase_kind(formula)
    current = usable_contributions.to_a
    return :new if current.empty?

    :upgrade if current.all? { |contribution| contribution.upgradable_to?(formula) }
  end

  # Le tarif réduit se déclare au moment de la vente. Un motif déjà enregistré n'est jamais remplacé.
  # Lève une erreur si le motif manque ; n'enregistre pas.
  def declare_reduced_rate!(reason:, proof: nil)
    return if reduced_rate_eligible?

    if reason.blank? || (reason == "Autre" && proof.blank?)
      raise I18n.t("services.errors.reduced_rate_needs_reason", name: full_name)
    end

    assign_attributes(reduced_rate_eligible: true, reduced_rate_reason: reason, reduced_rate_proof: proof.presence)
  end

  # Premier jour du renouvellement : le lendemain de la fin de l'adhésion en cours, quand elle se
  # termine bientôt. nil s'il est trop tôt, ou si la suivante est déjà vendue.
  def membership_renewal_date
    current = current_membership
    return unless current&.expiring_soon?
    return if memberships.active.exists?(started_at: (current.ended_at + 1.day)..)

    current.ended_at + 1.day
  end

  # Read from the birth date on the day it is asked: the stored is_minor is only refreshed
  # when the record is saved. Without a birth date, it is what the team ticked.
  def minor?
    birth_date.present? ? self.class.minor_birth_date?(birth_date) : is_minor
  end

  # The "Mineur" reason stops giving the reduced rate on the 18th birthday, even if the record
  # has not been saved since. Another reason can then be declared (declare_reduced_rate!).
  def reduced_rate_eligible?
    super && !(reduced_rate_reason == "Mineur" && !minor?)
  end

  # Lien « Activer mon espace » (docs/domain/happy_path_flows.md §9) : signé pour CETTE fiche,
  # envoyé à son email. Invalide dès que le compte existe (usage unique) ou que l'email change
  # (une faute de frappe corrigée tue les liens partis à la mauvaise adresse).
  generates_token_for :account_activation, expires_in: 7.days do
    [ email, user&.id ]
  end

  def can_activate_account?
    !archived? && user.nil? && email.present?
  end

  # Moins de 18 ans aujourd'hui : règle unique (fiche, formulaire du comptoir).
  def self.plausible_birth_date?(birth_date, on: Date.current)
    birth_date.present? && birth_date.between?(on.years_ago(PLAUSIBLE_AGES.max + 1), on.years_ago(PLAUSIBLE_AGES.min))
  end

  def self.minor_birth_date?(birth_date)
    birth_date.present? && birth_date > 18.years.ago.to_date
  end

  scope :with_user_account, -> { joins(:user) }
  scope :without_user_account, -> { where.missing(:user) }
  scope :by_name, lambda { |query|
    where("first_name LIKE ? OR last_name LIKE ?",
          "%#{query}%", "%#{query}%")
  }
  scope :minors, -> { where(is_minor: true) }

  # Adhérent / non adhérent (docs/glossary.md) : toujours d'après Membership.ongoing.
  scope :with_active_membership, -> { where(id: Membership.ongoing.select(:person_id)) }
  scope :without_active_membership, -> { where.not(id: Membership.ongoing.select(:person_id)) }

  scope :with_expiring_membership, lambda {
    where(id: Membership.ongoing.where(ended_at: ..Membership::EXPIRING_WINDOW.from_now.to_date).select(:person_id))
  }
  # Non adhérent qui a déjà eu une adhésion (« Expirée »), par opposition à « Jamais adhéré ».
  scope :with_expired_membership, -> { without_active_membership.where(id: Membership.select(:person_id)) }
  scope :without_membership, -> { where.missing(:memberships) }
  # The one rule to find a person in the back office (decision of 2026-12-23): name, first name and
  # member number (PersonNameSearch), email from 3 characters, phone from 4 digits whatever the
  # spaces, dots or +33 it was typed or stored with.
  PHONE_DIGITS_SQL = "REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(people.phone, ' ', ''), '.', ''), '-', ''), '+33', '0'), '(0)', '')"
  scope :search_by_contact, lambda { |query|
    term = query.to_s.strip
    found = where(id: PersonNameSearch.matching(term).select(:id))
    found = found.or(where("people.email LIKE ? ESCAPE '!'", "%#{sanitize_sql_like(term, '!')}%")) if term.length >= 3
    digits = term.gsub(/\D/, "").sub(/\A33/, "0")
    found = found.or(where("#{PHONE_DIGITS_SQL} LIKE ?", "%#{digits}%")) if digits.length >= 4 && term.match?(/\A[\d\s.\-+()]+\z/)
    found
  }

  include SoftDeletable
  include Humanizable
  include Dateable
  include EmailNormalizable

  def has_financial_data?
    # A membership whose end date has passed no longer blocks, even if nothing set its status back.
    payments.exists? || memberships.active.exists?(ended_at: Date.current..)
  end

  def archive!
    return false if has_financial_data?

    super
  end

  private

  # NOTE: the stored is_minor and "Mineur" reason are only refreshed on save. Read minor? and
  # reduced_rate_eligible? instead of the columns: they follow the birth date.
  def birth_date_possible
    return if birth_date.blank?

    errors.add(:birth_date, :invalid) unless birth_date.between?(MAX_AGE.years.ago.to_date, Date.current)
  end

  # Without a birth date, is_minor is what the team ticked on the record.
  def compute_minor_status
    self.is_minor = self.class.minor_birth_date?(birth_date) if birth_date.present?
    sync_reduced_rate_for_minor if birth_date.present? || is_minor? || is_minor_changed?
  end

  def sync_reduced_rate_for_minor
    if is_minor
      self.reduced_rate_eligible = true
      self.reduced_rate_reason = "Mineur"
      self.reduced_rate_proof = nil
    elsif reduced_rate_reason == "Mineur"
      # Person just became an adult — clear the minor-specific reduced rate.
      self.reduced_rate_eligible = false
      self.reduced_rate_reason = nil
    end
  end

  def email_not_used_by_other_user_account
    return if email.blank? || errors[:email].any?
    return unless Identity::EmailPolicy.person_email_conflicts_with_other_user?(email: email, current_person_id: id)

    errors.add(:email, "est déjà utilisée par un autre compte web")
  end

  def reduced_rate_consistency
    return unless reduced_rate_eligible?

    if reduced_rate_reason.blank?
      errors.add(:reduced_rate_reason, "doit être renseigné pour un tarif réduit")
      return
    end

    unless REDUCED_RATE_REASONS.include?(reduced_rate_reason)
      errors.add(:reduced_rate_reason, "n'est pas une raison de tarif réduit valide")
    end

    return unless reduced_rate_reason == "Autre" && reduced_rate_proof.blank?

    errors.add(:reduced_rate_proof, "doit être renseigné quand la raison de tarif réduit est Autre")
  end
end
