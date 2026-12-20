# frozen_string_literal: true

# Un « point de repère » de la page À propos : une année, son texte et une photo facultative.
class Milestone < ApplicationRecord
  include AttachedImageValidatable

  YEARS = 1900..2100

  has_one_attached :photo

  # Case « Retirer la photo » du formulaire admin.
  attribute :remove_photo, :boolean, default: false

  validates :title, presence: true
  validates :year, presence: true, uniqueness: true
  validates :year, numericality: { only_integer: true, in: YEARS }, allow_nil: true
  validate -> { validate_image_attachment(photo) }

  # Une nouvelle photo envoyée en même temps l'emporte sur la case cochée.
  before_validation -> { self.photo = nil }, if: -> { remove_photo && attachment_changes["photo"].nil? }

  scope :visible, -> { where(visible: true) }
  scope :chronological, -> { order(:year) }
  scope :latest_first, -> { order(year: :desc) }

  # Calculé d'après l'année : personne n'a rien à changer au 1er janvier.
  def status
    case year <=> Date.current.year
    when -1 then :past
    when 0 then :present
    else :future
    end
  end

  # Photo du site public, toujours en WebP comme la galerie.
  def photo_variant(width)
    photo.variant(resize_to_limit: [ width, width ], format: :webp, saver: { quality: 80 })
  end
end
