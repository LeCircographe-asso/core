# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::GalleryAlbums", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:image_path) { Rails.root.join("app/assets/images/lelieu1.webp") }

  before { login_as(admin) }

  it "creates an album linked to an event, as a draft by default" do
    event = create(:event)

    expect do
      post admin_gallery_albums_path, params: { gallery_album: { title: "Gala de fin d'année", event_id: event.id } }
    end.to change(GalleryAlbum, :count).by(1)

    album = GalleryAlbum.last
    expect(album).to have_attributes(slug: "gala-de-fin-d-annee", event: event, status: "draft", created_by_user: admin)
    expect(response).to redirect_to(edit_admin_gallery_album_path(album))
  end

  it "sends the albums address, which has no list page, to the gallery" do
    get "/admin/gallery_albums"

    expect(response).to redirect_to(admin_gallery_photos_path)
  end

  it "renders the album page with its photos" do
    album = GalleryAlbum.create!(title: "Gala")
    GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" }, gallery_album: album, caption: "Final")

    get edit_admin_gallery_album_path(album)

    expect(response).to have_http_status(:success)
    expect(response.body).to include("Final")
  end

  it "keeps an old linked event selectable on the edit page" do
    old_event = create(:event, date: 5.years.ago)
    create_list(:event, 2, date: 1.week.from_now)
    album = GalleryAlbum.create!(title: "Archive", event: old_event)

    get edit_admin_gallery_album_path(album)

    expect(response.body).to include(%(<option selected="selected" value="#{old_event.id}">))
  end

  it "publishes the album" do
    album = GalleryAlbum.create!(title: "Gala")

    patch admin_gallery_album_path(album), params: { gallery_album: { status: "published" } }

    expect(album.reload).to be_published
  end

  it "keeps the photos outside albums when the album is deleted" do
    album = GalleryAlbum.create!(title: "Gala")
    photo = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" }, gallery_album: album)

    expect { delete admin_gallery_album_path(album) }.to change(GalleryAlbum, :count).by(-1)

    expect(photo.reload.gallery_album).to be_nil
    expect(response).to redirect_to(admin_gallery_photos_path)
  end

  it "is refused to volunteers" do
    login_as(create(:user, :volunteer))

    expect { post admin_gallery_albums_path, params: { gallery_album: { title: "Gala" } } }.not_to change(GalleryAlbum, :count)
  end
end
