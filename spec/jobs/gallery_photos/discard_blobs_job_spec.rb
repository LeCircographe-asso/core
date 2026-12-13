# frozen_string_literal: true

require "rails_helper"

RSpec.describe GalleryPhotos::DiscardBlobsJob do
  def blob(name)
    ActiveStorage::Blob.create_and_upload!(io: StringIO.new("data"), filename: name, content_type: "image/webp")
  end

  it "deletes the files no photo uses" do
    leftover = blob("leftover.webp")

    described_class.perform_now([ leftover.id ])

    expect(ActiveStorage::Blob.exists?(leftover.id)).to be(false)
    expect(leftover.service.exist?(leftover.key)).to be(false)
  end

  it "keeps a file attached in the meantime" do
    photo = GalleryPhoto.create!(image: { io: Rails.root.join("app/assets/images/admin.webp").open, filename: "a.webp", content_type: "image/webp" })

    described_class.perform_now([ photo.image.blob.id ])

    expect(photo.reload.image).to be_attached
  end

  it "ignores files already deleted" do
    expect { described_class.perform_now([ -1 ]) }.not_to raise_error
  end

  it "is retried when the bucket refuses" do
    leftover = blob("leftover.webp")
    allow_any_instance_of(ActiveStorage::Blob).to receive(:purge).and_raise(StandardError, "Forbidden") # rubocop:disable RSpec/AnyInstance

    expect { described_class.perform_now([ leftover.id ]) }.to have_enqueued_job(described_class)
  end
end
