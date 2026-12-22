# frozen_string_literal: true

# Alerte des super admins quand la sauvegarde de la nuit échoue (Backups::NightlySnapshotJob).
# Le même échec figure aussi dans l'écran admin « Rapports de bug » : le mail est là pour que
# quelqu'un le voie le matin même, sans aller chercher.
class BackupMailer < ApplicationMailer
  self.invites_reply = false # alert for the super admins

  def snapshot_failed(errors)
    @errors = Array(errors)
    @environment = Rails.env
    recipients = User.not_deleted.super_admin.pluck(:email_address).compact_blank
    return if recipients.empty?

    mail(to: recipients, subject: t("mailers.backup_mailer.snapshot_failed.subject", environment: @environment))
  end
end
