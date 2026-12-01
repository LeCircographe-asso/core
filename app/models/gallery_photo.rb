# frozen_string_literal: true

class GalleryPhoto < ApplicationRecord
  include AttachedImageValidatable

  has_one_attached :image
  belongs_to :created_by_user, class_name: "User", optional: true
  belongs_to :gallery_album, optional: true

  normalizes :caption, with: ->(value) { value.strip.presence }

  validates :image, presence: true
  validates :caption, length: { maximum: 200 }
  validate :validate_image

  before_validation :set_position, on: :create

  scope :ordered, -> { order(:position, :created_at) }
  scope :without_album, -> { where(gallery_album_id: nil) }
  # Galerie publique : photos hors album ou dans un album publié (un brouillon ne publie rien).
  scope :publicly_visible, -> { without_album.or(where(gallery_album_id: GalleryAlbum.published.select(:id))) }

  # Envoi groupé depuis l'admin : chaque fichier devient une photo ; renvoie [enregistrées, refusées].
  def self.upload_many(images:, album:, uploaded_by:)
    photos = Array(images).compact_blank.map { |image| new(image: image, gallery_album: album, created_by_user: uploaded_by) }
    photos.partition(&:save)
  end

  # Toujours servi en WebP (mieux compressé que JPEG/PNG à qualité égale) quel
  # que soit le format d'origine — chargement rapide garanti côté public.
  def thumb
    image.variant(resize_to_fill: [ 400, 400 ], format: :webp, saver: { quality: 75 })
  end

  # Texte alternatif : légende, sinon titre de l'album.
  def alt_text
    caption || gallery_album&.title
  end

  def full
    image.variant(resize_to_limit: [ 1600, 1600 ], format: :webp, saver: { quality: 82 })
  end

  private

  def validate_image
    validate_image_attachment(image)
  end

  def set_position
    self.position ||= self.class.maximum(:position).to_i + 1
  end
end
