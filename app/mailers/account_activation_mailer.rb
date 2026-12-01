# frozen_string_literal: true

# Adressé à la fiche (Person), qui n'a pas encore de compte web.
class AccountActivationMailer < ApplicationMailer
  def invite(person)
    @person = person
    @activation_url = edit_account_activation_url(token: person.generate_token_for(:account_activation))
    mail to: person.email, subject: I18n.t("mailers.account_activation_mailer.invite.subject"),
         reply_to: "contact@lecircographe.fr"
  end
end
