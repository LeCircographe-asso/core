# frozen_string_literal: true

# Article public. Brouillon tant qu'il n'a pas de date de publication : invisible du public
# (blogs_controller, /actualites). L'interrupteur `blog` (FeatureFlag) masque tout, publié ou non.
class Blog < ApplicationRecord
  include AttachedImageValidatable
  include Sluggable

  slugged_from :title

  STATUSES = %w[draft published].freeze

  has_rich_text :content
  has_one_attached :cover_image
  has_many :tag_blogs, dependent: :destroy
  has_many :tags, through: :tag_blogs

  validate -> { validate_image_attachment(cover_image) }

  scope :published, -> { where.not(published_at: nil) }
  scope :latest_first, -> { order(published_at: :desc, id: :desc) }

  def draft?
    published_at.nil?
  end

  def status
    draft? ? "draft" : "published"
  end

  # Modifier un article publié garde sa date ; le remettre en brouillon l'efface.
  def status=(value)
    case value.to_s
    when "published" then self.published_at ||= Time.current
    when "draft" then self.published_at = nil
    end
  end
end
