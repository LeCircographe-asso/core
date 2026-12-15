# frozen_string_literal: true

module Accounts
  # Change l'email de connexion d'un compte depuis l'administration.
  # Règles (cf. docs/domain/role_permissions.md) :
  # - éditeur admin/super_admin de rang strictement supérieur (User#can_manage_account_of?) ;
  #   son propre email se change dans Mon espace, avec code de vérification ;
  # - une demande de changement en cours côté Mon espace est annulée ;
  # - le compte est déconnecté partout : il se reconnecte avec la nouvelle adresse ;
  # - l'ancienne adresse est prévenue, l'événement d'audit ne contient que des identifiants.
  class LoginEmailChanger < BaseService
    attribute :user_id, :integer
    attribute :email_address, :string
    attribute :changed_by_id, :integer

    validates :user_id, :changed_by_id, :email_address, presence: true

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      user = User.find(user_id)
      changed_by = User.find(changed_by_id)
      return failure(I18n.t("services.errors.insufficient_permissions.login_email_change")) unless changed_by.can_manage_account_of?(user)

      previous_email = user.email_address
      user.email_address = email_address
      return success(user: user, message: I18n.t("services.success.login_email_unchanged")) unless user.email_address_changed?

      User.transaction do
        user.save!
        ContactEmailSync.call(user: user, previous_email: previous_email)
        user.clear_email_change_request!
        user.sessions.destroy_all
      end
      notify(user, previous_email, changed_by)

      success(user: user, message: I18n.t("services.success.login_email_changed", name: user.full_name))
    rescue ActiveRecord::RecordInvalid => e
      failure(I18n.t("services.validation.invalid_data_with_details", details: e.record.errors.full_messages.to_sentence))
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    end

    private

    def notify(user, previous_email, changed_by)
      UserMailer.login_email_changed(user, previous_email).deliver_later
      ActiveSupport::Notifications.instrument(
        "user.login_email_changed",
        user_id: user.id,
        person_id: user.person_id,
        changed_by_id: changed_by.id
      )
    end
  end
end
