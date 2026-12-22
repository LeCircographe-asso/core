# frozen_string_literal: true

require "rails_helper"

RSpec.describe GalleryPhoto, type: :model do
  let(:image_path) { Rails.root.join("app/assets/images/lelieu1.webp") }

  it "is invalid without an image" do
    photo = GalleryPhoto.new
    expect(photo).not_to be_valid
    expect(photo.errors[:image]).to be_present
  end

  it "is valid with an attached image" do
    photo = GalleryPhoto.new
    photo.image.attach(io: File.open(image_path), filename: "lelieu1.webp")
    expect(photo).to be_valid
  end

  it "assigns the next position automatically" do
    first = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" })
    second = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "b.webp" })

    expect(second.position).to eq(first.position + 1)
  end

  it "orders by position" do
    first = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "a.webp" })
    second = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "b.webp" })
    second.update!(position: 0)

    expect(GalleryPhoto.ordered).to eq([ second, first ])
  end

  it "rejects a file larger than MAX_UPLOAD_SIZE" do
    photo = GalleryPhoto.new
    photo.image.attach(io: File.open(image_path), filename: "lelieu1.webp")
    allow(photo.image.blob).to receive(:byte_size).and_return(GalleryPhoto::MAX_UPLOAD_SIZE + 1)

    expect(photo).not_to be_valid
    expect(photo.errors[:image].join).to include("10 Mo")
  end

  it "rejects a non-image content type" do
    photo = GalleryPhoto.new
    photo.image.attach(io: File.open(image_path), filename: "notes.txt", content_type: "text/plain", identify: false)

    expect(photo).not_to be_valid
    expect(photo.errors[:image].join).to include("image")
  end

  # Runs the Active Storage :vips variant processor end to end: a broken
  # image_processing upgrade only fails here, when a variant is generated.
  describe "variants" do
    let(:photo) do
      GalleryPhoto.create!(image: { io: File.open(Rails.root.join("app/assets/images/about.jpg")), filename: "about.jpg",
                                    content_type: "image/jpeg" })
    end

    def processed_image(variant)
      variant.processed.image.blob.open { |file| Vips::Image.new_from_file(file.path, access: :sequential) }
    end

    it "generates a square WebP thumb" do
      image = processed_image(photo.thumb)

      expect(photo.thumb.processed.image.blob.content_type).to eq("image/webp")
      expect([ image.width, image.height ]).to eq([ 400, 400 ])
    end

    it "generates a WebP full view no larger than 1600 px" do
      image = processed_image(photo.full)

      expect(photo.full.processed.image.blob.content_type).to eq("image/webp")
      expect([ image.width, image.height ].max).to be <= 1600
    end
  end

  describe "#archive_original!" do
    include ActiveJob::TestHelper

    let(:jpeg_with_exif) do
      path = Rails.root.join("tmp/exif_source.jpg").to_s
      Vips::Image.new_from_file(Rails.root.join("app/assets/images/about.jpg").to_s)
                 .icc_transform("srgb", input_profile: "srgb") # embeds an ICC colour profile
                 .mutate { |image| image.set_type!(GObject::GSTR_TYPE, "exif-ifd0-Artist", "Circographe") }
                 .jpegsave(path)
      path
    end

    def create_photo(path, filename:, content_type:)
      GalleryPhoto.create!(image: { io: File.open(path), filename: filename, content_type: content_type })
    end

    it "is enqueued once the photo is created" do
      expect { create_photo(image_path, filename: "a.webp", content_type: "image/webp") }
        .to have_enqueued_job(GalleryPhotos::ArchiveOriginalJob)
    end

    it "keeps the upload untouched in the archive service and serves a WebP master without EXIF but with its colour profile" do
      photo = create_photo(jpeg_with_exif, filename: "gala.jpg", content_type: "image/jpeg")
      uploaded_checksum = photo.image.blob.checksum

      photo.archive_original!
      photo.reload

      expect(photo.original.blob).to have_attributes(service_name: "archive", checksum: uploaded_checksum,
                                                     content_type: "image/jpeg", filename: ActiveStorage::Filename.new("gala.jpg"))
      expect(photo.image.blob).to have_attributes(service_name: "test", content_type: "image/webp",
                                                  filename: ActiveStorage::Filename.new("gala.webp"))
      photo.image.blob.open do |file|
        fields = Vips::Image.new_from_file(file.path).get_fields
        expect(fields.grep(/exif|xmp|iptc/)).to be_empty
        expect(fields).to include("icc-profile-data")
      end
    end

    it "caps the master to WEB_MASTER_SIZE" do
      stub_const("GalleryPhoto::WEB_MASTER_SIZE", 100)
      photo = create_photo(jpeg_with_exif, filename: "gala.jpg", content_type: "image/jpeg")

      photo.archive_original!

      photo.reload.image.blob.open do |file|
        expect([ Vips::Image.new_from_file(file.path).width, Vips::Image.new_from_file(file.path).height ].max).to eq(100)
      end
    end

    it "is idempotent" do
      photo = create_photo(image_path, filename: "a.webp", content_type: "image/webp")
      photo.archive_original!
      original_blob = photo.reload.original.blob

      expect { photo.archive_original! }.not_to(change { photo.reload.image.blob.id })
      expect(photo.original.blob).to eq(original_blob)
    end

    it "changes nothing when the archive refuses the upload, then succeeds on retry" do
      photo = create_photo(jpeg_with_exif, filename: "gala.jpg", content_type: "image/jpeg")
      uploaded_blob = photo.image.blob
      archive = ActiveStorage::Blob.services.fetch(:archive)
      allow(archive).to receive(:upload).and_raise(StandardError, "Forbidden")

      expect { photo.archive_original! }.to raise_error("Forbidden")
      perform_enqueued_jobs(only: GalleryPhotos::DiscardBlobsJob)
      expect(ActiveStorage::Blob.where(service_name: "archive")).to be_empty
      photo = GalleryPhoto.find(photo.id)
      expect(photo.original).not_to be_attached
      expect(photo.image.blob).to eq(uploaded_blob)
      expect(photo.image.blob.service.exist?(uploaded_blob.key)).to be(true)

      allow(archive).to receive(:upload).and_call_original
      photo.archive_original!
      expect(photo.reload.original.blob.service.exist?(photo.original.blob.key)).to be(true)
    end

    it "discards the archived copy when the web master cannot be made" do
      photo = create_photo(jpeg_with_exif, filename: "gala.jpg", content_type: "image/jpeg")
      allow(photo).to receive(:web_master).and_raise(StandardError, "vips")

      expect { photo.archive_original! }.to raise_error("vips")
        .and have_enqueued_job(GalleryPhotos::DiscardBlobsJob)
      expect(GalleryPhoto.find(photo.id).original).not_to be_attached
      expect(ActiveStorage::Blob.where(service_name: "archive")).not_to be_empty # deleted by the job, not inline

      perform_enqueued_jobs(only: GalleryPhotos::DiscardBlobsJob)
      expect(ActiveStorage::Blob.where(service_name: "archive")).to be_empty
    end

    it "leaves GIFs untouched to keep animations" do
      photo = GalleryPhoto.create!(image: { io: File.open(image_path), filename: "anim.gif", content_type: "image/gif", identify: false })

      photo.archive_original!

      expect(photo.reload.original).not_to be_attached
      expect(photo.image.blob.content_type).to eq("image/gif")
    end

    it "purges the archived original with the photo (GDPR erasure)" do
      photo = create_photo(image_path, filename: "a.webp", content_type: "image/webp")
      photo.archive_original!
      original_blob = photo.reload.original.blob

      perform_enqueued_jobs { photo.destroy }

      expect(ActiveStorage::Blob.exists?(original_blob.id)).to be(false)
    end
  end
end
