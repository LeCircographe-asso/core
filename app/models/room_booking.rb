# frozen_string_literal: true

# Demande de réservation de la salle (temps d'accueil en création). Créée depuis le formulaire de contact
# ou à la main par un admin, puis ajustée au fil des échanges. Une plage de jours aux mêmes heures, sauf jours particuliers (RoomBookingDay).
class RoomBooking < ApplicationRecord
  include BroadcastsSidebarBadge
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[project_name]

  broadcasts_sidebar_badge :room_bookings, -> { awaiting_answer.count }

  # Demandes en cours / terminées, dans l'ordre du parcours.
  OPEN_STATUSES = %w[received in_discussion option].freeze
  CLOSED_STATUSES = %w[declined cancelled].freeze
  # Statuts qui bloquent le créneau : les heures doivent être connues.
  HOLDING_STATUSES = %w[option confirmed].freeze
  # Statuts qui ont un email pour le demandeur (RoomBookingMailer). L'accusé de réception part avec la
  # demande publique ; les autres, au changement de statut si l'équipe le laisse coché, ou depuis la fiche.
  REQUESTER_EMAIL_STATUSES = %w[received confirmed declined cancelled].freeze
  STATUS_CHANGE_EMAIL_STATUSES = %w[confirmed declined cancelled].freeze
  # Borne les calculs jour par jour (le formulaire est public).
  MAX_DAYS = 366
  TEXT_MAX_LENGTH = ContactMessage::BODY_MAX_LENGTH
  REQUESTER_NOTE_MAX_LENGTH = 1000

  belongs_to :contact_message, optional: true
  belongs_to :updated_by_user, class_name: "User", optional: true
  has_many :days, -> { order(:date) }, class_name: "RoomBookingDay", inverse_of: :room_booking, dependent: :destroy
  accepts_nested_attributes_for :days, allow_destroy: true, reject_if: :blank_day?

  # Coché par l'admin pour tenir un créneau malgré une autre réservation ; ne vaut que pour cet enregistrement.
  attribute :allow_overlap, :boolean, default: false

  enum :status, { received: 0, in_discussion: 1, option: 2, confirmed: 3, declined: 4, cancelled: 5 }, validate: true

  normalizes :contact_name, :project_name, with: ->(value) { value.squish }
  normalizes :contact_email, with: ->(value) { value.strip.downcase }

  validates :contact_name, :project_name, presence: true, length: { maximum: 120 }
  validates :contact_email, presence: true, format: { with: Identity::EmailPolicy::FORMAT, if: :contact_email_changed? }
  validates :contact_message_id, uniqueness: true, allow_nil: true
  validates :starts_on, :ends_on, presence: true
  validates :participants_count, numericality: { only_integer: true, in: 1..500 }, allow_nil: true
  validates :description, :technical_needs, :internal_notes, length: { maximum: TEXT_MAX_LENGTH }
  # Prix convenu avec la compagnie : un repère pour les admins. Jamais un paiement, donc absent des recettes ;
  # absent aussi des emails (room_booking_summary) et du planning vu par les bénévoles. Vide = pas convenu, 0 = gratuit.
  validates :agreed_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than: 100_000_000 }, allow_nil: true
  validates :daily_start_time, :daily_end_time, presence: true, if: :holds_slot?
  validates :ends_on, comparison: { greater_than_or_equal_to: :starts_on, message: :before_start },
                      if: -> { starts_on && ends_on }
  validates :daily_end_time, comparison: { greater_than: :daily_start_time, message: :before_start },
                             if: -> { daily_start_time && daily_end_time }
  validate :period_length
  validate :days_fit_period
  validate :slot_is_free, if: -> { holds_slot? && slot_changed? && !allow_overlap }
  # Le public ne demande que des dates à venir ; un admin peut saisir une réservation passée.
  validates :starts_on, comparison: { greater_than_or_equal_to: -> { Date.current }, message: :in_past },
                        on: :public_request, if: :starts_on

  scope :open_requests, -> { where(status: OPEN_STATUSES) }
  scope :holding, -> { where(status: HOLDING_STATUSES) }
  scope :closed, -> { where(status: CLOSED_STATUSES) }
  # Decision of 2026-12-22: once its last day is over, a request leaves "En cours", "Confirmées" and
  # the menu badge by itself and is listed under "Passées". No state to set by hand.
  scope :not_over, -> { where(ends_on: Date.current..) }
  scope :over, -> { where(ends_on: ...Date.current).where.not(status: CLOSED_STATUSES) }
  scope :awaiting_answer, -> { received.not_over }
  scope :chronological, -> { order(:starts_on, :id) }

  def self.new_from(contact_message, **attributes)
    new(contact_message: contact_message, contact_name: contact_message.name, contact_email: contact_message.email,
        description: contact_message.body, **attributes)
  end

  def holds_slot?
    HOLDING_STATUSES.include?(status)
  end

  def requester_email?
    REQUESTER_EMAIL_STATUSES.include?(status)
  end

  # Envoie au demandeur l'email du statut actuel et le note sur la demande. false s'il n'y en a pas
  # pour ce statut, si les envois sont coupés (MAILER_DELIVERIES_ENABLED : rien ne partirait, rien n'est
  # noté) ou si la mise en file échoue (Active Job renvoie false sans lever).
  # note : mot de l'équipe joint à cet email, gardé avec lui sur la fiche.
  def notify_requester!(note: nil)
    return false unless requester_email? && RoomBookingMailer.perform_deliveries
    return false unless RoomBookingMailer.with(room_booking: self, note: note).public_send(status).deliver_later

    update_columns(requester_notified_status: status, requester_notified_at: Time.current, requester_notified_note: note) # rubocop:disable Rails/SkipsModelValidations
    true
  end

  # « Répondre » écrit à l'adresse qui reçoit les demandes de salle.
  def team_email
    contact_message&.recipient_email || ContactMessage.recipient_email_for("creative_hosting") || AssociationProfile.email
  end

  def agreed_price_euros
    agreed_price_cents && (agreed_price_cents / 100.0)
  end

  # Un montant illisible est gardé tel quel pour être refusé : Priceable en ferait 0, donc « gratuit ».
  def agreed_price_euros=(value)
    amount = value.to_s.gsub(/[[:space:]]/, "")
    self.agreed_price_cents = amount.match?(Priceable::EURO_AMOUNT) ? Priceable.euros_to_cents(amount) : value.presence
  end

  # Créneaux réels, un par jour utilisé ; vide tant que la période n'est pas exploitable.
  def slots
    return [] unless valid_period?

    special = active_days.index_by(&:date)
    (starts_on..ends_on).filter_map do |date|
      day = special[date]
      next if day&.unused?

      TimeSlot.for(date, day ? day.start_time : daily_start_time, day ? day.end_time : daily_end_time)
    end
  end

  def conflicts
    RoomBookingConflicts.new(self)
  end

  # Mise à jour par l'équipe. Une demande prise en charge, ou créée par l'équipe depuis un message,
  # marque aussi ce message « traité ».
  def review(attributes, by:)
    created = new_record?
    transaction do
      next false unless update(attributes.merge(updated_by_user: by))

      contact_message.mark_handled!(by: by) if contact_message&.pending? && (created || !received?)
      true
    end
  end

  private

  def valid_period?
    starts_on && ends_on && ends_on >= starts_on && (ends_on - starts_on) < MAX_DAYS
  end

  def active_days
    days.reject(&:marked_for_destruction?)
  end

  # Ligne vide ajoutée par erreur ; une ligne existante vidée reste, elle, une erreur à corriger.
  def blank_day?(attributes)
    attributes["id"].blank? && attributes.values_at("date", "start_time", "end_time").all?(&:blank?)
  end

  def period_length
    return unless starts_on && ends_on && (ends_on - starts_on) >= MAX_DAYS

    errors.add(:ends_on, :period_too_long, count: MAX_DAYS)
  end

  def days_fit_period
    dates = active_days.filter_map(&:date)
    errors.add(:days, :duplicated) if dates.uniq.size < dates.size
    errors.add(:days, :outside_period) if valid_period? && dates.any? { |date| !date.between?(starts_on, ends_on) }
    errors.add(:days, :all_unused) if valid_period? && slots.empty?
  end

  def slot_changed?
    new_record? || status_changed? || starts_on_changed? || ends_on_changed? ||
      daily_start_time_changed? || daily_end_time_changed? || days.any?(&:changed_for_autosave?)
  end

  def slot_is_free
    errors.add(:base, :slot_taken) if conflicts.blocking.any?
  end
end
