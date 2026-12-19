# frozen_string_literal: true

# Notification interne d'un message du formulaire de contact (lot 2). Objet « [Contact · Sujet] Nom » :
# étiquette stable pour les filtres Gmail, à ne pas changer sans mettre à jour les filtres de la boîte.
# « Répondre » écrit au visiteur.
class ContactMailer < ApplicationMailer
  self.subject_prefix = nil
  helper RoomBookingsHelper

  def new_message(contact_message)
    @contact_message = contact_message
    @email_title = I18n.t("mailers.contact_mailer.new_message.title")
    @category_label = I18n.t("contact_messages.categories.#{contact_message.category}")

    mail(
      to: contact_message.recipient_email,
      reply_to: contact_message.email,
      subject: I18n.t("mailers.contact_mailer.new_message.subject", category: @category_label, name: contact_message.name)
    )
  end
end
