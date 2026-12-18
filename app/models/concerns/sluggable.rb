# frozen_string_literal: true

# Readable public address (/events/gala-2026 instead of /events/12), like GalleryAlbum.
# The slug is set once at creation from the source attribute and never follows later edits,
# so shared links keep working. Old numeric addresses still resolve (find_by_param!), and the
# public controllers redirect them to the readable one.
module Sluggable
  extend ActiveSupport::Concern

  SLUG_FORMAT = /\A[a-z0-9-]+\z/

  included do
    class_attribute :slug_source, instance_writer: false
    validates :slug, presence: true, uniqueness: true, format: { with: SLUG_FORMAT }
    before_validation :set_slug, on: :create
  end

  class_methods do
    def slugged_from(attribute)
      self.slug_source = attribute
    end

    # Slug first; a number is an old address (links in sent emails, bookmarks).
    def find_by_param!(value)
      value = value.to_s
      find_by(slug: value) || (value.match?(/\A\d+\z/) ? find(value) : raise(ActiveRecord::RecordNotFound))
    end

    def unique_slug_for(text, scope: all)
      base = text.to_s.parameterize.presence || model_name.singular
      candidate = base
      suffix = 1
      candidate = "#{base}-#{suffix += 1}" while scope.exists?(slug: candidate)
      candidate
    end
  end

  def to_param
    slug.presence || super
  end

  # True when the address used was not the readable one: the caller redirects (301).
  def readable_param_differs?(param)
    slug.present? && param.to_s != slug
  end

  private

  def set_slug
    return if slug.present?

    self.slug = self.class.unique_slug_for(public_send(slug_source))
  end
end
