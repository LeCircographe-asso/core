# frozen_string_literal: true

# Album public de la galerie (/galerie/<slug>). Un brouillon n'existe pas pour le public.
class GalleryAlbumsController < ApplicationController
  allow_unauthenticated_access

  def show
    @album = GalleryAlbum.find_by!(slug: params.expect(:slug))
    raise ActiveRecord::RecordNotFound if @album.draft? && !current_user&.can_access_admin_zone?

    @photos = @album.photos.with_attached_image
  end
end
