# frozen_string_literal: true

require "rails_helper"

# Public gallery albums (lot 6, G2 and G5).
RSpec.describe "Gallery albums", type: :request do
  let(:image_path) { Rails.root.join("app/assets/images/lelieu1.webp") }

  def photo_in(album, caption: nil)
    GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" }, gallery_album: album, caption: caption)
  end

  it "lists published albums on the gallery page" do
    published = GalleryAlbum.create!(title: "Gala 2026", status: :published)
    photo_in(published)
    GalleryAlbum.create!(title: "Album en préparation")

    get page_path("gallery")

    expect(response.body).to include("Gala 2026", gallery_album_path(published))
    expect(response.body).not_to include("Album en préparation")
  end

  # A transform on an ancestor makes position: fixed relative to it: the enlarged photo opened off screen.
  it "keeps the lightbox out of animated blocks" do
    get page_path("gallery")

    lightbox = Nokogiri::HTML(response.body).at_css("[data-lightbox-target='dialog']")
    expect(lightbox).to be_present
    expect(lightbox.ancestors(".fade-in")).to be_empty
  end

  it "shows a published album with its captions as alt text" do
    album = GalleryAlbum.create!(title: "Gala 2026", status: :published)
    photo_in(album, caption: "Final au trapèze")

    get gallery_album_path(album)

    expect(response).to have_http_status(:success)
    expect(response.body).to include("Gala 2026", 'alt="Final au trapèze"')
  end

  it "hides a draft album from visitors" do
    get gallery_album_path(GalleryAlbum.create!(title: "Brouillon"))

    expect(response).to have_http_status(:not_found)
  end

  it "links a published event to its published album and back" do
    event = create(:event, status: :published)
    album = GalleryAlbum.create!(title: "Gala 2026", status: :published, event: event)

    get event_path(event)
    expect(response.body).to include(gallery_album_path(album), I18n.t("events.show.photos"))

    get gallery_album_path(album)
    expect(response.body).to include(event_path(event))
  end
end
