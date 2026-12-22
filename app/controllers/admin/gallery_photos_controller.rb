# frozen_string_literal: true

module Admin
  # Photos de la galerie : envoi groupé (dans un album ou non), légende, déplacement, ordre, suppression.
  class GalleryPhotosController < BaseController
    before_action :set_breadcrumbs
    require_permission "gallery.manage", only: %i[create update destroy reorder original]

    def index
      @albums = GalleryAlbum.ordered.includes(photos: { image_attachment: :blob })
      @gallery_photos = GalleryPhoto.without_album.ordered.with_attached_image.with_attached_original
      add_breadcrumb I18n.t("breadcrumbs.admin.gallery_photos.gallery"), nil
    end

    def reorder
      Array(params[:ids]).each_with_index do |id, index|
        GalleryPhoto.find_by(id: id.to_i)&.update(position: index + 1)
      end
      head :ok
    end

    def create
      album = GalleryAlbum.find_by(id: params.dig(:gallery_photo, :gallery_album_id))
      saved, refused = GalleryPhoto.upload_many(images: params.dig(:gallery_photo, :images), album: album,
                                                uploaded_by: Current.user)

      flash[:notice] = t(".success", count: saved.size) if saved.any?
      flash[:alert] = refused.flat_map { |photo| photo.errors.full_messages }.uniq.to_sentence.presence || t(".no_file") if saved.empty?
      redirect_to back_path(album), status: :see_other
    end

    def update
      photo = GalleryPhoto.find(params.expect(:id))
      previous_album = photo.gallery_album

      if photo.update(params.expect(gallery_photo: %i[caption gallery_album_id]))
        redirect_to back_path(previous_album), notice: t(".success"), status: :see_other
      else
        redirect_to back_path(previous_album), alert: photo.errors.full_messages.to_sentence, status: :see_other
      end
    end

    # HD original still carries its EXIF (GPS): served only to a signed-in admin, never via a
    # public Active Storage URL (those never expire).
    # TODO: show a message when the archive cannot be reached (it is a 500 page today).
    def original
      photo = GalleryPhoto.find(params.expect(:id))
      return head :not_found unless photo.original.attached?

      send_data photo.original.download, filename: photo.original.filename.to_s,
                                         type: photo.original.content_type, disposition: :attachment
    end

    def destroy
      photo = GalleryPhoto.find(params.expect(:id))
      photo.destroy
      redirect_to back_path(photo.gallery_album), notice: t(".success"), status: :see_other
    end

    private

    def back_path(album)
      album ? edit_admin_gallery_album_path(album) : admin_gallery_photos_path
    end

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end
  end
end
