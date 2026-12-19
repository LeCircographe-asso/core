# frozen_string_literal: true

class User < ApplicationRecord
  include Roleable
  include Dateable
  include BroadcastsDashboardStats
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[deleted deleted_at person_id]

  after_create_commit :broadcast_dashboard_stats

  EMAIL_CHANGE_CODE_TTL = 15.minutes
  MIN_PASSWORD_LENGTH = 10

  attr_accessor :cgu, :privacy_policy

  before_validation :ensure_person_for_new_record, on: :create

  # Liens « choisir un mot de passe » : usage unique (le sel change avec le mot de passe) et
  # morts si l'email de connexion change (le lien est parti à l'ancienne adresse).
  # Mot de passe oublié : une heure, comme le dit l'email.
  generates_token_for :password_reset, expires_in: 1.hour do
    [ password_salt&.last(10), email_address ]
  end

  # Compte créé par l'équipe : le lien de l'email de bienvenue, lu parfois des jours plus tard.
  generates_token_for :account_setup, expires_in: 7.days do
    [ password_salt&.last(10), email_address ]
  end

  # reset_token: false, sinon Rails 8 remplace le jeton ci-dessus par le sien (15 minutes).
  has_secure_password reset_token: false

  enum :system_role, { super_admin: 0, admin: 1, volunteer: 2, no_role: 3 }

  alias_attribute :email, :email_address

  # Relation avec Person (nouvelle architecture)
  belongs_to :person

  # Relations Person-Based Architecture
  has_many :sessions, dependent: :destroy
  has_many :event_interests, dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy

  # Relations via Person (nouvelles)
  has_many :memberships, through: :person
  has_many :payments, through: :person
  has_many :contributions, through: :person
  has_many :attendances, through: :person

  # Délégation des attributs personnels vers Person
  delegate :first_name, :last_name, :full_name, :phone, :email, :address,
           :birth_date, :emergency_contact_name, :emergency_contact_phone,
           :notes, :occupation, :specialty, :image_rights, :get_involved,
           :dyslexic_font, :zip_code, :town, :country,
           to: :person, prefix: false, allow_nil: true

  # Override newsletter_subscribed to read from NewsletterSubscriber
  def newsletter_subscribed
    return false unless person.present? && person.email.present?

    person.newsletter_subscribed?
  end

  normalizes :email_address, with: ->(e) { e&.strip&.downcase }

  validates :email_address, presence: true
  validates :email_address, format: { with: Identity::EmailPolicy::FORMAT }, allow_blank: true, if: :email_address_changed?
  validates :person, presence: true
  # nil when the password is not being changed: older, shorter passwords still sign in.
  validates :password, length: { minimum: MIN_PASSWORD_LENGTH }, allow_nil: true
  validate :password_not_blank
  validate :password_not_common
  validate :email_uniqueness_and_identity_consistency
  validates :cgu, acceptance: { message: :must_accept }, unless: :created_by_admin?
  validates :privacy_policy, acceptance: { message: :must_accept }, unless: :created_by_admin?

  def welcome_send
    return if no_role?
    return if Rails.env.test?
    return if email_address.blank? # Don't send email if no email address

    if created_by_admin?
      # Generate password reset URL for admin-created users
      # Hors requête (rake, console, service), les url_helpers n'ont aucun hôte : on réutilise celui du mailer.
      reset_url = Rails.application.routes.url_helpers.edit_password_url(
        token: generate_token_for(:account_setup), **Rails.application.config.action_mailer.default_url_options.to_h
      )
      UserMailer.welcome_by_admin(self, reset_url).deliver_later
    else
      UserMailer.welcome_email(self).deliver_later
    end
  end

  # Accès à la zone /admin (super_admin, admin, volunteer) ; les droits fins passent par #can?.
  # Forced re-authentication after inactivity: short on shared front-desk computers for staff,
  # a week for members (a forgotten phone or shared computer does not stay signed in for good).
  IDLE_TIMEOUTS = { "super_admin" => 15.minutes, "admin" => 15.minutes, "volunteer" => 30.minutes }.freeze
  MEMBER_IDLE_TIMEOUT = 7.days

  def idle_timeout
    IDLE_TIMEOUTS.fetch(system_role, MEMBER_IDLE_TIMEOUT)
  end

  # CGU et politique de confidentialité acceptées (horodatées) depuis leur dernière version
  # (LegalTexts) : sinon la prochaine page demande le consentement (ConsentsController).
  # Comptes créés avant l'activation par lien, par le staff, ou textes modifiés depuis.
  def consent_required?
    outdated_legal_texts.any?
  end

  # Déjà accepté une fois, mais un texte a changé depuis : la page le dit.
  def consent_renewal?
    terms_accepted_at.present? && privacy_accepted_at.present? && consent_required?
  end

  def outdated_legal_texts
    { terms: terms_accepted_at, privacy: privacy_accepted_at }
      .select { |text, accepted_at| accepted_at.nil? || accepted_at < LegalTexts.consent_since(text) }
      .keys
  end

  def accept_terms_and_privacy(terms:, privacy:)
    unless terms.to_s == "1" && privacy.to_s == "1"
      errors.add(:base, I18n.t("consents.edit.required"))
      return false
    end

    now = Time.current
    # Horodatage seul : un compte ancien aux données imparfaites ne doit pas bloquer le consentement.
    update_columns(terms_accepted_at: now, privacy_accepted_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations
    ActiveSupport::Notifications.instrument("account.consent_recorded", user_id: id)
    true
  end

  # Premiers pas de l'espace membre (happy_path_flows.md §9) : la bannière d'accueil reste
  # tant qu'il en manque un et qu'elle n'a pas été masquée.
  def welcome_steps
    {
      coordinates: person.phone.present? && person.address.present?,
      membership: person.memberships.exists?
    }
  end

  def show_welcome?
    welcome_dismissed_at.nil? && !welcome_steps.values.all?
  end

  def can_access_admin_zone?
    can?("admin_zone.access")
  end

  # Rôles que cet utilisateur a le droit d'attribuer à un autre compte.
  # super_admin peut distribuer tout sauf super_admin ; admin peut distribuer
  # volunteer/no_role uniquement ; les autres rôles ne peuvent rien assigner.
  # Seule source de vérité : utilisée à la fois pour peupler un <select> et pour
  # valider côté serveur (Admin::MemberCreationForm, Accounts::Updater).
  def assignable_roles
    return User.system_roles.keys - %w[super_admin] if super_admin?
    return %w[volunteer no_role] if admin?

    []
  end

  def can_assign_role?(target_role)
    assignable_roles.include?(target_role.to_s)
  end

  # Peut modifier le rôle actuel de other_user : jamais le sien, et seulement sur
  # un compte de rang strictement inférieur (un admin ne touche ni aux autres
  # admins ni aux super_admins). Le nouveau rôle doit en plus passer can_assign_role?.
  # Conséquence : un super_admin n'est jamais rétrogradable depuis l'interface,
  # ce qui protège aussi contre la perte du dernier super_admin.
  def can_change_role_of?(other_user)
    return false if other_user.nil? || other_user == self
    return false if assignable_roles.empty?

    has_higher_permissions?(other_user)
  end

  # Gérer le compte web d'un autre (email de connexion) : admin/super_admin, rang strictement
  # supérieur, jamais le sien (Mon espace, avec code). Même règle de rang que les rôles :
  # empêche un admin de prendre le compte d'un pair ou d'un super_admin.
  def can_manage_account_of?(other_user)
    return false if other_user.nil? || other_user == self

    can?("accounts.manage") && has_higher_permissions?(other_user)
  end

  def created_by_admin?
    created_by_admin == true
  end

  def has_higher_permissions?(other_user)
    return false if other_user.nil?

    # Get the integer values of the roles
    self_role_value = User.system_roles[system_role]
    other_role_value = User.system_roles[other_user.system_role]

    # Handle nil roles - nil means no permissions (lowest level)
    return false if self_role_value.nil?
    return true if other_role_value.nil?

    # Lower number means higher permissions in the enum
    self_role_value < other_role_value
  end

  def subordinate_roles
    current_role_value = User.system_roles[system_role]

    return [] if current_role_value.nil?

    # Get all roles with higher values (lower permissions) than current role
    User.system_roles.select { |_, value| value > current_role_value }.keys
  end

  def active_membership?
    person&.has_active_membership? || false
  end

  scope :not_deleted, -> { where(deleted: [ false, nil ], deleted_at: nil) }
  # Open accounts whose role holds this permission.
  scope :allowed_to, ->(permission) { not_deleted.where(system_role: Permissions.roles_granted(permission)) }

  def deleted?
    deleted == true || deleted_at.present?
  end

  # Closes the web account only: sign-in is refused and every session ends, but the Person record
  # (contact, memberships, payments, attendances) stays intact, so a super_admin can reopen it
  # (Admin::MembersController#restore). Erasing personal data is a separate, deliberate GDPR step.
  def archive!
    return false if deleted?

    transaction do
      sessions.destroy_all
      push_subscriptions.destroy_all
      update!(deleted: true, deleted_at: Time.current)
    end
    true
  end

  # Staff accounts carry audit links (payments recorded, events created…): they are closed by an admin.
  def self_closable?
    !can?("admin_zone.access")
  end

  def restore!
    update!(deleted: false, deleted_at: nil)
  end

  # Standard destroy method - no soft deletion

  def email_uniqueness_and_identity_consistency
    return if email_address.blank?
    return errors.add(:email_address, "est déjà utilisé par un autre compte web") if User.where(email_address: email_address).where.not(id: id).exists?
    return unless Identity::EmailPolicy.user_email_conflicts_with_other_person?(email: email_address, current_person_id: person_id)

    errors.add(:email_address, "est déjà celui d'une autre fiche")
  end

  def is_interested_in?(event_id)
    event_interests.exists?(event_id: event_id)
  end

  def store_email_change_request!(new_email:, code:)
    update!(
      pending_email_address: new_email,
      email_change_code_digest: BCrypt::Password.create(code),
      email_change_code_sent_at: Time.current
    )
  end

  def email_change_code_valid?(candidate_code)
    return false if email_change_code_digest.blank?

    BCrypt::Password.new(email_change_code_digest).is_password?(candidate_code.to_s)
  rescue BCrypt::Errors::InvalidHash
    false
  end

  def email_change_code_expired?
    return true if email_change_code_sent_at.blank?

    email_change_code_sent_at < EMAIL_CHANGE_CODE_TTL.ago
  end

  # A code was sent and can still be typed.
  def email_change_pending?
    pending_email_address.present? && !email_change_code_expired?
  end

  def clear_email_change_request!
    update!(
      pending_email_address: nil,
      email_change_code_digest: nil,
      email_change_code_sent_at: nil
    )
  end

  private

  # has_secure_password lets ten spaces through.
  def password_not_blank
    errors.add(:password, :blank) if password.to_s != "" && password.blank?
  end

  # Only a password being set is checked: older ones still sign in.
  def password_not_common
    errors.add(:password, :too_common) if password.present? && CommonPassword.include?(password)
  end

  def ensure_person_for_new_record
    return if person.present?

    self.person = Person.new(
      first_name: "Web",
      last_name: "User",
      email: email_address
    )
    person.skip_membership_validation = true
  end
end
