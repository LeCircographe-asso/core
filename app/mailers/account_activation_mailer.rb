# frozen_string_literal: true

# Adressé à la fiche (Person), qui n'a pas encore de compte web.
class AccountActivationMailer < ApplicationMailer
  def invite(person, newsletter: false)
    @person = person
    @activation_url = edit_account_activation_url(token: person.generate_token_for(:account_activation), newsletter: (1 if newsletter))
    mail to: person.email, subject: I18n.t("mailers.account_activation_mailer.invite.subject"),
         reply_to: REPLY_TO
  end
end
