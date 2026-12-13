# frozen_string_literal: true

module GalleryPhotos
  # Deletes the files left by a failed archive (GalleryPhoto#archive_original!), in its own job:
  # when the bucket refuses, each delete can wait up to 60 s, and the archive job must not.
  # A file attached in the meantime is kept. A refused delete does not stop the others:
  # the job tries every file, then raises so the retry only meets the files still there.
  class DiscardBlobsJob < ApplicationJob
    queue_as :default
    retry_on StandardError, wait: :polynomially_longer, attempts: 3

    def perform(blob_ids)
      errors = []
      ActiveStorage::Blob.where(id: blob_ids).find_each do |blob|
        blob.purge unless blob.attachments.exists?
      rescue StandardError => e
        errors << e
      end
      raise errors.first if errors.any?
    end
  end
end
