# frozen_string_literal: true

# Événement public (spectacle, atelier, bénévolat…). Visible du public une fois publié ; la
# billetterie éventuelle est externe (`ticketing_url`, HelloAsso ou autre). Décisions E1–E9 du lot 5.
class Event < ApplicationRecord
  include Categorizable
  include Dateable
  include AttachedImageValidatable
  include Sluggable
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[name]

  slugged_from :name

  # Ancienne adresse d'image, plus lue : ignorée tant que la colonne existe, pour qu'un site
  # déjà déployé ne la cherche plus quand une migration ultérieure la supprimera.
  self.ignored_columns += %w[picture_url]

  SUMMARY_MAX_LENGTH = 160
  PAPER_LIST_DAYS = 30

  belongs_to :creator, class_name: "User"
  has_many :event_interests, dependent: :destroy
  has_many :gallery_albums, dependent: :nullify
  # Qui est venu. Le registre survit à l'événement : il porte des présences.
  has_one :attendance_list, dependent: :nullify
  has_one_attached :image
  has_rich_text :description

  # Catégories — voir docs/glossary.md.
  enum :category, { show: 0, workshop: 1, volunteering: 2, other: 3 }
  # Brouillon tant qu'un admin ne l'a pas publié : invisible du public (events_controller#show, home, /actualites).
  enum :status, { draft: 0, published: 1 }

  normalizes :summary, :location, :ticketing_url, with: ->(value) { value.strip.presence }

  validates :name, :date, :category, presence: true
  validates :summary, length: { maximum: SUMMARY_MAX_LENGTH }
  validates :price_cents, :reduced_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :capacity, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :ticketing_url, format: { with: %r{\Ahttps://\S+\z} }, allow_nil: true
  validate :ends_after_start
  validate :reduced_price_below_price
  validate -> { validate_image_attachment(image) }

  # Same rule as #over?: an event stays upcoming until it ends; without an end time, the whole day counts.
  NOT_OVER = "(events.ends_at IS NOT NULL AND events.ends_at >= :now) OR (events.ends_at IS NULL AND events.date >= :day)"
  scope :upcoming, -> { where(NOT_OVER, now: Time.zone.now, day: Time.zone.now.beginning_of_day) }
  scope :past, -> { where.not(NOT_OVER, now: Time.zone.now, day: Time.zone.now.beginning_of_day) }
  scope :by_date, -> { order(:date) }
  scope :on_day, ->(day) { where("events.date <= ? AND COALESCE(events.ends_at, events.date) >= ?", day.end_of_day, day.beginning_of_day) }

  # Sans heure de fin, la journée entière compte.
  def over?
    (ends_at || date.end_of_day).past?
  end

  # L'accueil de l'événement ouvre le jour même et le reste 30 jours, pour saisir une feuille papier.
  # Une adhésion y est datée du jour de l'événement : plus tard, elle serait déjà bien entamée.
  def front_desk_open?
    Date.current.between?(date.to_date, last_day + PAPER_LIST_DAYS)
  end

  # Jour de présence d'un passage enregistré maintenant : aujourd'hui pendant l'événement, son dernier jour ensuite.
  def attendance_date
    Date.current.clamp(date.to_date, last_day)
  end

  # Le registre de l'événement, créé au premier pointage (un seul par événement : index unique).
  def attendance_list!
    return attendance_list if attendance_list

    AttendanceList.create_or_find_by!(event_id: id) do |list|
      list.assign_attributes(name: name, list_type: :event, status: :open, start_date: date,
                             end_date: [ ends_at, date.end_of_day ].compact.max)
    end
    reload_attendance_list
  end

  def title
    name
  end

  # Accroche des cartes et de la description SEO ; à défaut, début de la description.
  def excerpt
    summary.presence || description.to_plain_text.squish.truncate(SUMMARY_MAX_LENGTH)
  end

  # Prix saisis en euros ; vide = gratuit (nil).
  def price_euros
    cents_to_euros(price_cents)
  end

  def price_euros=(value)
    self.price_cents = euros_to_cents_or_nil(value)
  end

  def reduced_price_euros
    cents_to_euros(reduced_price_cents)
  end

  def reduced_price_euros=(value)
    self.reduced_price_cents = euros_to_cents_or_nil(value)
  end

  def free?
    price_cents.to_i.zero?
  end

  # Toujours servies en WebP, comme la galerie.
  def card_image
    image.variant(resize_to_fill: [ 800, 600 ], format: :webp, saver: { quality: 78 })
  end

  def cover_image
    image.variant(resize_to_limit: [ 1600, 1600 ], format: :webp, saver: { quality: 82 })
  end

  private

  def last_day
    (ends_at || date).to_date
  end

  def cents_to_euros(cents)
    cents && format("%.2f", cents / 100.0)
  end

  def euros_to_cents_or_nil(value)
    Priceable.euros_to_cents(value) if value.to_s.strip.present?
  end

  # Un tarif réduit suppose un plein tarif (sinon l'événement est affiché gratuit) et ne le dépasse pas.
  def reduced_price_below_price
    return if reduced_price_cents.nil?
    return if price_cents.to_i.positive? && reduced_price_cents <= price_cents

    errors.add(:reduced_price_cents, :below_price)
  end

  def ends_after_start
    return if ends_at.blank? || date.blank? || ends_at > date

    errors.add(:ends_at, :after_start)
  end
end
