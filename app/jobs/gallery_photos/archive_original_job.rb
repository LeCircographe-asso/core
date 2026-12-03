# frozen_string_literal: true

module GalleryPhotos
  class ArchiveOriginalJob < ApplicationJob
    queue_as :default
    # Archive bucket unreachable: retry later, the served image stays the uploaded one meanwhile.
    retry_on StandardError, wait: :polynomially_longer, attempts: 5
    discard_on ActiveJob::DeserializationError, ActiveStorage::FileNotFoundError

    def perform(photo)
      photo.archive_original!
    end
  end
end
