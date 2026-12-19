# frozen_string_literal: true

class Person < ApplicationRecord
  include PersonPaymentReporting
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

  attr_accessor :skip_membership_validation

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

  # Très probablement la même personne : même nom et même date de naissance.
  def self.same_identity(first_name, last_name, birth_date)
    key = identity_key(first_name, last_name)
    where(birth_date: birth_date).select { |person| identity_key(person.first_name, person.last_name) == key }
  end

  def full_name
    "#{first_name} #{last_name}"
  end

  def formatted_member_number
    return "Non assigné" if member_number.blank?

    parsed = MemberNumbers.parse(member_number)
    return member_number unless parsed

    "#{parsed[:year]} - #{parsed[:type]} - ##{parsed[:number]}"
  end

  def member_number_details
    return nil if member_number.blank?

    MemberNumbers.parse(member_number)
  end

  def member_number_history
    member_number_histories.order(:assigned_at)
  end

  def current_member_number_history
    member_number_histories.current.first
  end

  def previous_member_numbers
    member_number_histories.historical.order(:assigned_at)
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

    self.skip_membership_validation = true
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
    else
      memberships.any? ? :expired : :none
    end
  end

  # Today needs a running membership. For a past day, one that covered it is enough, even if it was
  # replaced (upgrade) or has expired since.
  def member_on?(date)
    covering = memberships.where("started_at <= :date AND ended_at >= :date", date: date)
    covering = date < Date.current ? covering.where.not(status: :pending) : covering.active
    covering.exists?
  end

  # A parent or visitor: a Basic membership lets them in for the day, without any contribution.
  def basic_visitor?
    current_membership&.membership_type&.basic? || false
  end

  def can_buy_contribution_formulas?
    return false unless current_membership

    current_membership.membership_type.circus?
  end

  # Ce qu'achète `membership_type` au comptoir (docs/domain/happy_path_flows.md §8) :
  # :new (aucune adhésion en cours), :upgrade (Basique → Cirque, immédiat, plein tarif),
  # :renewal (expire dans les 30 jours : renouvelée à sa date de fin), nil (déjà couverte).
  # Seule règle de vente, pour tous les écrans : voir People::MembershipSale.
  def membership_purchase_kind(membership_type)
    current = current_membership
    return :new unless current
    return :upgrade if current.basic? && membership_type.circus?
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

  # Équivalent SQL de #can_buy_contribution_formulas?, pour filtrer une recherche
  # (ex. picker de bénéficiaires) sans devoir charger puis rejeter chaque candidat
  # en Ruby. Garder les deux définitions alignées si la règle change.
  scope :eligible_for_contribution_formulas, -> { joins(:memberships).merge(Membership.active.current.circus).distinct }

  def minor?
    is_minor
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

  def adult?
    !is_minor
  end

  def allows_rate_kind?(rate_kind)
    allowed_rate_kinds.include?(rate_kind.to_s.presence || "standard")
  end

  def allowed_rate_kinds
    kinds = [ "standard" ]
    kinds << "reduced" if reduced_rate_eligible?
    kinds
  end

  scope :with_user_account, -> { joins(:user) }
  scope :without_user_account, -> { where.missing(:user) }
  scope :by_name, lambda { |query|
    where("first_name LIKE ? OR last_name LIKE ?",
          "%#{query}%", "%#{query}%")
  }
  scope :with_email, -> { where.not(email: [ nil, "" ]) }
  scope :with_phone, -> { where.not(phone: [ nil, "" ]) }
  scope :minors, -> { where(is_minor: true) }
  scope :adults, -> { where(is_minor: false) }

  # Adhérent / non adhérent (docs/glossary.md) : toujours d'après Membership.ongoing.
  scope :with_active_membership, -> { where(id: Membership.ongoing.select(:person_id)) }
  scope :without_active_membership, -> { where.not(id: Membership.ongoing.select(:person_id)) }

  scope :main_people, lambda {
    where(
      id: Person.joins(:user).select(:id)
    ).or(
      where(
        id: Person.group(:first_name, :last_name)
            .having("COUNT(*) = 1")
            .select(:id)
      )
    )
  }

  scope :with_expiring_membership, lambda {
    where(id: Membership.ongoing.where(ended_at: ..Membership::EXPIRING_WINDOW.from_now.to_date).select(:person_id))
  }
  # Non adhérent qui a déjà eu une adhésion (« Expirée »), par opposition à « Jamais adhéré ».
  scope :with_expired_membership, -> { without_active_membership.where(id: Membership.select(:person_id)) }
  scope :without_membership, -> { where.missing(:memberships) }
  scope :search_by_contact, lambda { |query|
    where(id: PersonNameSearch.matching(query).select(:id))
      .or(where("people.email LIKE :term OR people.phone LIKE :term", term: "%#{query}%"))
  }

  include SoftDeletable
  include Humanizable
  include Dateable
  include EmailNormalizable

  def has_financial_data?
    payments.exists? || memberships.exists?(status: :active)
  end

  def archive!
    return false if has_financial_data?

    super
  end

  def safe_to_merge_with?(other_person)
    return false if other_person.nil?
    return false if id == other_person.id

    return false if user.present? && other_person.user.present? && user.id != other_person.user.id

    true
  end

  private

  def must_have_active_membership
    return if new_record?
    return if memberships.active.any?
    return if skip_membership_validation

    errors.add(:base, "Une adhésion active est obligatoire")
  end

  private

  # NOTE: is_minor and the associated reduced rate are recomputed on each save.
  # If a person turns 18 between two saves, the flag won't auto-update until
  # the record is next written. Consider a nightly job if real-time accuracy matters.
  def birth_date_possible
    return if birth_date.blank?

    errors.add(:birth_date, :invalid) unless birth_date.between?(MAX_AGE.years.ago.to_date, Date.current)
  end

  def compute_minor_status
    return unless birth_date.present?

    self.is_minor = self.class.minor_birth_date?(birth_date)
    sync_reduced_rate_for_minor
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
