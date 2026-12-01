# frozen_string_literal: true

class User < ApplicationRecord
  include Roleable
  include Dateable
  include BroadcastsDashboardStats

  after_create_commit :broadcast_dashboard_stats

  EMAIL_CHANGE_CODE_TTL = 15.minutes

  attr_accessor :cgu, :privacy_policy

  before_validation :ensure_person_for_new_record, on: :create
  after_create :generate_password_reset_token

  # Configuration du token de réinitialisation de mot de passe
  generates_token_for :password_reset, expires_in: 15.minutes do
    # On utilise le salt du mot de passe pour invalider le token si le mot de passe change
    password_salt&.last(10)
  end

  has_secure_password

  enum :system_role, { super_admin: 0, admin: 1, volunteer: 2, web_visitor: 3 }

  alias_attribute :email, :email_address

  # Relation avec Person (nouvelle architecture)
  belongs_to :person

  # Relations Person-Based Architecture
  has_many :sessions, dependent: :destroy
  has_many :event_attendees, dependent: :destroy
  has_many :events, through: :event_attendees
  has_many :event_interests, dependent: :destroy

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

  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :person, presence: true
  validate :email_uniqueness_and_identity_consistency
  validates :cgu, acceptance: { message: :must_accept }, unless: :created_by_admin?
  validates :privacy_policy, acceptance: { message: :must_accept }, unless: :created_by_admin?

  # (can_edit_member_numbers? maintenant dans le module Roleable)

  # Anonymize personal data after soft deletion
  def anonymize_personal_data
    update!(
      email_address: "deleted_#{id}@example.com"
    )

    # Anonymiser les données de la Person liée
    person&.update!(
      first_name: "Deleted",
      last_name: "User",
      address: nil,
      phone: nil,
      email: "deleted_#{id}@example.com"
    )

    # Deactivate any active memberships
    memberships.where(status: "active").find_each do |membership|
      membership.update!(status: "inactive")
    end
  end

  def welcome_send
    return if web_visitor?
    return if Rails.env.test?
    return if email_address.blank? # Don't send email if no email address

    # Skip email sending in seeds
    return if caller.any? { |line| line.include?("db/seeds") }

    if created_by_admin?
      # Generate password reset URL for admin-created users
      # Hors requête (rake, console, service), les url_helpers n'ont aucun hôte : on réutilise celui du mailer.
      reset_url = Rails.application.routes.url_helpers.edit_password_url(
        token: password_reset_token, **Rails.application.config.action_mailer.default_url_options.to_h
      )
      UserMailer.welcome_by_admin(self, reset_url).deliver_later
    else
      UserMailer.welcome_email(self).deliver_later
    end
  end

  # Accès à la zone /admin (super_admin, admin, volunteer). Pour "peut administrer"
  # (super_admin/admin uniquement), voir Roleable#can_administer?.
  # Forced re-authentication after inactivity on shared front-desk computers.
  # nil means no idle timeout (public visitors).
  IDLE_TIMEOUTS = { "super_admin" => 15.minutes, "admin" => 15.minutes, "volunteer" => 30.minutes }.freeze

  def idle_timeout
    IDLE_TIMEOUTS[system_role]
  end

  def can_access_admin_zone?
    %w[admin super_admin volunteer].include?(system_role)
  end

  # Rôles que cet utilisateur a le droit d'attribuer à un autre compte.
  # super_admin peut distribuer tout sauf super_admin ; admin peut distribuer
  # volunteer/web_visitor uniquement ; les autres rôles ne peuvent rien assigner.
  # Seule source de vérité : utilisée à la fois pour peupler un <select> et pour
  # valider côté serveur (Admin::MemberCreationForm, UserManagement::UserUpdater).
  def assignable_roles
    return User.system_roles.keys - %w[super_admin] if super_admin?
    return %w[volunteer web_visitor] if admin?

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

    can_administer? && has_higher_permissions?(other_user)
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

  def self.find_by_password_reset_token!(token)
    id = Rails.application.message_verifier(:password_reset).verify(token)
    find(id)
  end

  # Method for backward compatibility - now delegated to person
  def full_name
    person&.full_name
  end

  # Méthode pour obtenir le nom de la personne (nouvelle architecture)
  def person_name
    person&.full_name
  end

  def system_role_before_type_cast
    # Return the raw value from the database
    self[:system_role]
  end

  # Date scopes (using created_at via Dateable)
  scope :today, -> { where(created_at: Date.current.beginning_of_day...Date.current.end_of_day) }
  scope :this_week, -> { where(created_at: Date.current.beginning_of_week.beginning_of_day..Date.current.end_of_week.end_of_day) }
  scope :this_month, -> { where(created_at: Date.current.beginning_of_month.beginning_of_day..Date.current.end_of_month.end_of_day) }
  scope :with_deleted, -> { all }

  # Class method to find or create a user with the same email
  def self.find_or_create_with_identity(email:, **attributes)
    existing_user = with_deleted.find_by(email_address: email.strip.downcase)
    if existing_user&.deleted?
      existing_user.restore
      existing_user.update(attributes)
      return existing_user
    end
    create(email_address: email, **attributes)
  end

  def deleted?
    deleted == true || deleted_at.present?
  end

  def archive!
    return false if deleted?

    sessions.destroy_all
    update!(deleted: true, deleted_at: Time.current)
    anonymize_personal_data
    true
  end

  def restore
    update(deleted: false, deleted_at: nil)
  end

  def restore!
    update!(deleted: false, deleted_at: nil)
  end

  # Standard destroy method - no soft deletion

  def email_uniqueness_and_identity_consistency
    return if email_address.blank?
    errors.add(:email_address, "est deja utilise") if User.where(email_address: email_address).where.not(id: id).exists?
    return unless Identity::EmailPolicy.user_email_conflicts_with_other_person?(email: email_address, current_person_id: person_id)

    errors.add(:email_address, "entre en conflit avec l'email d'une autre personne")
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

  def clear_email_change_request!
    update!(
      pending_email_address: nil,
      email_change_code_digest: nil,
      email_change_code_sent_at: nil
    )
  end

  private

  def ensure_person_for_new_record
    return if person.present?

    self.person = Person.new(
      first_name: "Web",
      last_name: "User",
      email: email_address
    )
    person.skip_membership_validation = true
  end

  def generate_password_reset_token
    return if Rails.env.test?

    generate_token_for(:password_reset)
  end

  # Méthodes obsolètes supprimées - les noms sont maintenant gérés par Person
  # capitalize_names et set_full_name ne sont plus nécessaires
end
