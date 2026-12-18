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

  it "shows each album card with its first photo and its number of photos" do
    first_album = GalleryAlbum.create!(title: "Gala 2026", status: :published)
    covers = [ photo_in(first_album, caption: "Ouverture"), photo_in(first_album) ]
    covers.last.update!(position: -1)
    other = GalleryAlbum.create!(title: "Stage d'été", status: :published)
    other_cover = photo_in(other)

    get page_path("gallery")

    cards = Nokogiri::HTML(response.body).css("a[href^='/galerie/']")
    card = ->(album) { cards.find { |link| link["href"] == gallery_album_path(album) } }
    expect(card.call(first_album).text).to include(I18n.t("gallery_albums.card.photos", count: 2))
    expect(card.call(first_album).at_css("img")["src"]).to include(covers.last.image.blob.signed_id)
    expect(card.call(other).at_css("img")["src"]).to include(other_cover.image.blob.signed_id)
  end

  it "never shows a draft album's photo in the news page carousel" do
    draft = GalleryAlbum.create!(title: "Album en préparation")
    hidden = photo_in(draft)
    published = photo_in(GalleryAlbum.create!(title: "Gala 2026", status: :published))

    get page_path("news")

    expect(response.body).to include(published.image.blob.signed_id)
    expect(response.body).not_to include(hidden.image.blob.signed_id)
  end

  # A transform on an ancestor makes position: fixed relative to it: the enlarged photo opened off screen.
  it "keeps the lightbox out of animated blocks" do
    get page_path("gallery")

    lightbox = Nokogiri::HTML(response.body).at_css("[data-lightbox-target='dialog']")
    expect(lightbox).to be_present
    expect(lightbox.ancestors("[data-gsap-reveal]")).to be_empty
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
