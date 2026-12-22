# frozen_string_literal: true

# Envoi direct Active Storage (POST /rails/active_storage/direct_uploads). Rails l'ouvre à tous : sans
# garde, n'importe qui peut créer des fichiers de la taille annoncée, jamais rattachés ni nettoyés.
# Seul l'éditeur Trix de l'admin (articles, événements) s'en sert : réservé au personnel connecté, 10 Mo max.
# Branché sur ActiveStorage::DirectUploadsController par config/initializers/active_storage_direct_uploads.rb.
module StaffDirectUploads
  extend ActiveSupport::Concern

  MAX_BYTE_SIZE = AttachedImageValidatable::MAX_UPLOAD_SIZE

  included do
    include Authentication

    # Réponses JSON pour le script d'envoi : pas de redirection vers la page de connexion.
    skip_before_action :require_authentication, :require_current_consent
    before_action :require_staff_session, :reject_oversized_upload
  end

  private

  def require_staff_session
    head :forbidden unless resume_session && Current.user&.can_access_admin_zone?
  end

  def reject_oversized_upload
    head :content_too_large if params.dig(:blob, :byte_size).to_i > MAX_BYTE_SIZE
  end
end
