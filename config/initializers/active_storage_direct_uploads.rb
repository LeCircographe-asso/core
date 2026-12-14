# frozen_string_literal: true

# Envoi direct Active Storage réservé au personnel connecté : voir app/controllers/concerns/staff_direct_uploads.rb.
Rails.application.config.to_prepare do
  ActiveStorage::DirectUploadsController.include(StaffDirectUploads) unless ActiveStorage::DirectUploadsController < StaffDirectUploads
end
