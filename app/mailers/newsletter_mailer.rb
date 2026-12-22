# frozen_string_literal: true

class NewsletterMailer < ApplicationMailer
  # Quelqu'un a saisi cette adresse sur le site : seule la personne qui la lit peut l'inscrire.
  def confirm(email)
    @confirm_url = newsletter_confirm_url(token: People::NewsletterConfirmation.token_for(email))
    mail to: email, subject: t("mailers.newsletter_mailer.confirm.subject")
  end
end
