# frozen_string_literal: true

module BlogsHelper
  # Couverture en WebP à la taille demandée ; telle quelle si elle n'est pas redimensionnable (SVG…).
  def blog_cover_source(blog, max_size)
    cover = blog.cover_image
    cover.variable? ? cover.variant(resize_to_limit: [ max_size, max_size ], format: :webp) : cover
  end
end
