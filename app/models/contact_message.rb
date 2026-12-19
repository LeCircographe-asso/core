# frozen_string_literal: true

# Message du formulaire de contact (lot 2, C1–C3) : conservé avant toute notification, pour qu'un
# email qui échoue ou une adresse non configurée ne perde jamais une demande. Traité depuis l'admin.
class ContactMessage < ApplicationRecord
  include BroadcastsSidebarBadge

  broadcasts_sidebar_badge :contact_messages, -> { to_handle.count }

  CATEGORIES = %w[general technical creative_hosting partnership].freeze
  LEGACY_CATEGORIES = { "residence" => "creative_hosting" }.freeze
  BODY_MAX_LENGTH = 5000
  # Boîte de réception par catégorie, repli sur l'adresse générale (docs/operations : CONTACT_EMAIL_*).
  RECIPIENT_ENV_KEYS = {
    "technical" => %w[CONTACT_EMAIL_TECHNICAL],
    "creative_hosting" => %w[CONTACT_EMAIL_CREATIVE_HOSTING CONTACT_EMAIL_RESIDENCE],
    "partnership" => %w[CONTACT_EMAIL_PARTNERSHIP]
  }.freeze

  belongs_to :person, optional: true
  belongs_to :handled_by_user, class_name: "User", optional: true
  has_one :room_booking, dependent: :nullify

  enum :status, { pending: 0, handled: 1 }

  normalizes :name, with: ->(value) { value.squish }
  normalizes :email, with: ->(value) { value.strip.downcase }
  normalizes :category, with: ->(value) { LEGACY_CATEGORIES.fetch(value.to_s, value.to_s) }

  validates :name, presence: true, length: { maximum: 120 }
  validates :email, presence: true, format: { with: Identity::EmailPolicy::FORMAT, if: :email_changed? }
  validates :category, inclusion: { in: CATEGORIES }
  validates :body, presence: true, length: { maximum: BODY_MAX_LENGTH }

  before_create :link_person

  scope :recent, -> { order(created_at: :desc) }
  # Une demande de salle se suit dans « Réservations de salle » : elle n'est pas comptée deux fois.
  scope :to_handle, -> { FeatureFlag.enabled?(:room_booking) ? pending.where.missing(:room_booking) : pending }

  # « [Contact · Sujet] Nom » : le même objet pour la notification et la réponse, afin que tout
  # l'échange garde son étiquette dans Gmail.
  def email_subject
    I18n.t("mailers.contact_mailer.new_message.subject", category: I18n.t("contact_messages.categories.#{category}"), name: name)
  end

  def recipient_email = self.class.recipient_email_for(category)

  def self.recipient_email_for(category)
    keys = RECIPIENT_ENV_KEYS.fetch(category, []) + %w[CONTACT_EMAIL_GENERAL]
    keys.lazy.filter_map { |key| ENV[key].presence }.first
  end

  def mark_handled!(by:)
    update!(status: :handled, handled_by_user: by, handled_at: Time.current)
  end

  private

  # Rattache la fiche de même email : l'historique des demandes apparaît côté CRM.
  def link_person
    self.person ||= Person.active.find_by(email: email)
  end
end
