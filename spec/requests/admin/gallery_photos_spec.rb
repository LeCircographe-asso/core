# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::GalleryPhotos", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:image_path) { Rails.root.join("app/assets/images/lelieu1.webp") }

  before { login_as(admin) }

  describe "GET /admin/gallery_photos" do
    it "returns http success" do
      get admin_gallery_photos_path
      expect(response).to have_http_status(:success)
    end

    it "links the archived HD original through the Rails proxy (bucket stays private)" do
      photo = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "gala.webp" })
      photo.archive_original!

      get admin_gallery_photos_path

      expect(response.body).to include(rails_storage_proxy_path(photo.reload.original, disposition: "attachment"))
    end
  end

  describe "POST /admin/gallery_photos" do
    it "attaches the uploaded image and creates a GalleryPhoto" do
      expect do
        post admin_gallery_photos_path, params: {
          gallery_photo: { images: [ Rack::Test::UploadedFile.new(image_path, "image/webp") ] }
        }
      end.to change(GalleryPhoto, :count).by(1)

      expect(response).to redirect_to(admin_gallery_photos_path)
      expect(GalleryPhoto.last.image).to be_attached
    end

    it "uploads several files at once into an album" do
      album = GalleryAlbum.create!(title: "Gala 2026")

      expect do
        post admin_gallery_photos_path, params: {
          gallery_photo: { gallery_album_id: album.id,
                           images: Array.new(2) { Rack::Test::UploadedFile.new(image_path, "image/webp") } }
        }
      end.to change(album.photos, :count).by(2)

      expect(response).to redirect_to(edit_admin_gallery_album_path(album))
    end

    it "warns when no file is sent" do
      expect { post admin_gallery_photos_path, params: { gallery_photo: { images: [ "" ] } } }.not_to change(GalleryPhoto, :count)

      expect(flash[:alert]).to eq(I18n.t("admin.gallery_photos.create.no_file"))
    end

    it "is forbidden for a volunteer" do
      login_as(create(:user, :volunteer))

      expect do
        post admin_gallery_photos_path, params: {
          gallery_photo: { images: [ Rack::Test::UploadedFile.new(image_path, "image/webp") ] }
        }
      end.not_to change(GalleryPhoto, :count)
    end
  end

  describe "PATCH /admin/gallery_photos/:id" do
    it "sets the caption and moves the photo into an album" do
      photo = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "lelieu1.webp" })
      album = GalleryAlbum.create!(title: "Atelier trapèze")

      patch admin_gallery_photo_path(photo), params: { gallery_photo: { caption: " Saut au trapèze ", gallery_album_id: album.id } }

      expect(photo.reload).to have_attributes(caption: "Saut au trapèze", gallery_album: album)
      expect(response).to redirect_to(admin_gallery_photos_path)
    end
  end

  describe "PATCH /admin/gallery_photos/reorder" do
    it "updates position from the given ids order" do
      first = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "lelieu1.webp" })
      second = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "lelieu1.webp" })

      patch reorder_admin_gallery_photos_path, params: { ids: [ second.id, first.id ] }

      expect(response).to have_http_status(:ok)
      expect(second.reload.position).to eq(1)
      expect(first.reload.position).to eq(2)
    end

    it "is forbidden for a volunteer" do
      login_as(create(:user, :volunteer))
      photo = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "lelieu1.webp" }, position: 1)

      patch reorder_admin_gallery_photos_path, params: { ids: [ photo.id ] }

      expect(photo.reload.position).to eq(1)
    end
  end

  describe "DELETE /admin/gallery_photos/:id" do
    it "destroys the photo" do
      photo = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "lelieu1.webp" })

      expect do
        delete admin_gallery_photo_path(photo)
      end.to change(GalleryPhoto, :count).by(-1)

      expect(response).to redirect_to(admin_gallery_photos_path)
    end
  end
end
