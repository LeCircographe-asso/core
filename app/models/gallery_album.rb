# frozen_string_literal: true

# Album de la galerie (lot 6, G1–G3, G7) : regroupe des photos, éventuellement liées à un événement.
# Supprimer un album ne supprime pas ses photos : elles reviennent dans « Toutes les photos ».
class GalleryAlbum < ApplicationRecord
  belongs_to :event, optional: true
  belongs_to :created_by_user, class_name: "User", optional: true
  has_many :photos, -> { ordered }, class_name: "GalleryPhoto", inverse_of: :gallery_album, dependent: :nullify

  enum :status, { draft: 0, published: 1 }

  normalizes :title, :description, with: ->(value) { value.strip.presence }

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, length: { maximum: 500 }
  validates :slug, presence: true, uniqueness: true, format: { with: /\A[a-z0-9-]+\z/ }

  before_validation :set_slug, :set_position, on: :create

  scope :ordered, -> { order(:position, created_at: :desc) }

  # URL stable (/galerie/<slug>) : le slug est fixé à la création, même si le titre change ensuite.
  def to_param
    slug
  end

  def cover_photo
    photos.first
  end

  private

  def set_slug
    return if slug.present? || title.blank?

    base = title.parameterize.presence || "album"
    self.slug = base
    suffix = 1
    self.slug = "#{base}-#{suffix += 1}" while self.class.exists?(slug: slug)
  end

  def set_position
    self.position ||= self.class.maximum(:position).to_i + 1
  end
end
