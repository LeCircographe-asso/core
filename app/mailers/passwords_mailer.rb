# frozen_string_literal: true

class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    mail subject: I18n.t("mailers.passwords_mailer.reset.subject"), to: user.email_address
  end

  # Un compte fermé demande un lien : on le lui dit, au lieu d'annoncer un email qui n'arrive jamais.
  def account_closed(user)
    mail subject: I18n.t("mailers.passwords_mailer.account_closed.subject"), to: user.email_address
  end

  def changed(user)
    @user = user
    mail subject: I18n.t("mailers.passwords_mailer.changed.subject"), to: user.email_address
  end
end
