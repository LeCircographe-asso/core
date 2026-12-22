# frozen_string_literal: true

class NewsletterMailer < ApplicationMailer
  # Quelqu'un a saisi cette adresse sur le site : seule la personne qui la lit peut l'inscrire.
  # Le lien de désinscription est déjà le sien : il servira aussi après la confirmation.
  def confirm(subscriber)
    @confirm_url = newsletter_confirm_url(token: subscriber.generate_token_for(:resubscription))
    @unsubscribe_url = newsletter_unsubscribe_url(token: subscriber.unsubscribe_token)
    mail to: subscriber.email, subject: t("mailers.newsletter_mailer.confirm.subject")
  end
end
