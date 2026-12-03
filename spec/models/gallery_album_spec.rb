# frozen_string_literal: true

require "rails_helper"

RSpec.describe GalleryAlbum, type: :model do
  it "derives a unique, stable slug from the title" do
    first = described_class.create!(title: "Gala d'été")
    second = described_class.create!(title: "Gala d'été")

    expect([ first.slug, second.slug ]).to eq(%w[gala-d-ete gala-d-ete-2])
    expect(first.to_param).to eq("gala-d-ete")

    first.update!(title: "Gala d'été 2026")
    expect(first.reload.slug).to eq("gala-d-ete")
  end

  it "keeps photos of draft albums off the public gallery" do
    image_path = Rails.root.join("app/assets/images/lelieu1.webp")
    loose = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" })
    published = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "b.webp" },
                                     gallery_album: described_class.create!(title: "Publié", status: :published))
    GalleryPhoto.create!(image: { io: File.open(image_path), filename: "c.webp" }, gallery_album: described_class.create!(title: "Brouillon"))

    expect(GalleryPhoto.publicly_visible).to contain_exactly(loose, published)
  end

  it "requires a title" do
    expect(described_class.new(title: " ")).not_to be_valid
  end

  it "uses the first photo as cover" do
    album = described_class.create!(title: "Atelier")
    image_path = Rails.root.join("app/assets/images/lelieu1.webp")
    first = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" }, gallery_album: album, position: 1)
    GalleryPhoto.create!(image: { io: File.open(image_path), filename: "b.webp" }, gallery_album: album, position: 2)

    expect(album.cover_photo).to eq(first)
  end
end
