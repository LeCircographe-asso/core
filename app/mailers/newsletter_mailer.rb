# frozen_string_literal: true

class NewsletterMailer < ApplicationMailer
  # Quelqu'un a saisi sur le site une adresse désinscrite : seule la personne qui la lit peut revenir dessus.
  def confirm(subscriber)
    @confirm_url = newsletter_confirm_url(token: subscriber.generate_token_for(:resubscription))
    mail to: subscriber.email, subject: t("mailers.newsletter_mailer.confirm.subject")
  end
end
