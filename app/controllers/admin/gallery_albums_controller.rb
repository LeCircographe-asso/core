# frozen_string_literal: true

module Admin
  # Albums de la galerie (lot 6) ; les photos d'un album se gèrent sur sa page d'édition.
  class GalleryAlbumsController < BaseController
    require_permission "gallery.manage"
    before_action :set_album, only: %i[edit update destroy]
    before_action :set_albums, only: %i[edit update]
    before_action :set_event_options, only: %i[new create edit update]
    before_action :set_breadcrumbs

    def new
      @album = GalleryAlbum.new
      add_breadcrumb t(".title"), nil
    end

    def create
      @album = GalleryAlbum.new(album_params.merge(created_by_user: Current.user))

      if @album.save
        redirect_to edit_admin_gallery_album_path(@album), notice: t(".success")
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
      add_breadcrumb @album.title, nil
    end

    def update
      if @album.update(album_params)
        redirect_to edit_admin_gallery_album_path(@album), notice: t(".success")
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @album.destroy
      redirect_to admin_gallery_photos_path, notice: t(".success"), status: :see_other
    end

    private

    def set_album
      @album = GalleryAlbum.find_by!(slug: params.expect(:id))
    end

    # Liste des albums pour déplacer une photo d'un album à l'autre.
    def set_albums
      @albums = GalleryAlbum.ordered
    end

    # 100 événements les plus récents, plus celui déjà lié : un lien ancien ne disparaît pas à l'enregistrement.
    def set_event_options
      events = Event.order(date: :desc).limit(100).to_a
      events.push(@album.event) if @album&.event && events.exclude?(@album.event)
      @event_options = events.map { |event| [ "#{I18n.l(event.date.to_date)} — #{event.name}", event.id ] }
    end

    def set_breadcrumbs
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t("breadcrumbs.admin.gallery_photos.gallery"), admin_gallery_photos_path
    end

    def album_params
      params.expect(gallery_album: %i[title description taken_on event_id status])
    end
  end
end
