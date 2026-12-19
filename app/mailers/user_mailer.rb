# frozen_string_literal: true

class UserMailer < ApplicationMailer
  # The member or the membership was deleted between the planning and the sending: nothing left to say.
  rescue_from(ActiveJob::DeserializationError) { |error| Rails.logger.info("[UserMailer] not sent: #{error.message}") }

  def welcome_by_admin(user, reset_password_url)
    @user = user
    @reset_password_url = reset_password_url
    @url = root_url
    @membership = user.person&.current_membership
    set_unsubscribe_url
    mail(
      to: @user.email_address,
      subject: I18n.t("mailers.user_mailer.welcome_by_admin.subject"),
      reply_to: REPLY_TO
    )
  end

  def welcome_email(user)
    @user = user
    @url = root_url
    @membership = user.person&.current_membership
    set_unsubscribe_url
    mail(
      to: @user.email_address,
      subject: I18n.t("mailers.user_mailer.welcome_email.subject"),
      reply_to: REPLY_TO
    )
  end

  # Adressé à la Person (pas au User) : un adhérent n'a pas forcément de compte web.
  # Il part jusqu'à trois jours après sa planification (MembershipExpirationReminderJob) : rien à
  # rappeler si, entre-temps, l'adhésion a été remplacée ou prolongée, ou l'adresse effacée.
  def membership_expiration_reminder(membership)
    @person = membership.person
    return unless membership.expiring_soon? && @person.email.present?

    @end_date = membership.ended_at
    mail(
      to: @person.email,
      subject: I18n.t("mailers.user_mailer.membership_expiration_reminder.subject"),
      reply_to: REPLY_TO
    )
  end

  def email_change_verification(user, new_email, code)
    @user = user
    @new_email = new_email
    @code = code
    @ttl_minutes = (User::EMAIL_CHANGE_CODE_TTL / 60).to_i

    mail(
      to: @new_email,
      subject: I18n.t("mailers.user_mailer.email_change_verification.subject")
    )
  end

  # Prévient l'ancienne adresse que l'email de connexion du compte a changé, par un admin ou par
  # le membre lui-même (Mon espace) : si ce n'était pas lui, il peut encore le signaler.
  def login_email_changed(user, previous_email, by_staff: true)
    @user = user
    @new_email = user.email_address
    @body_key = by_staff ? "body" : "body_self"

    # Le texte invite à répondre en cas de doute : la réponse doit arriver à l'équipe.
    mail(to: previous_email, subject: I18n.t("mailers.user_mailer.login_email_changed.subject"), reply_to: REPLY_TO)
  end

  # Google was linked to an existing account at its first « Continuer avec Google »
  # (docs/domain/happy_path_flows.md §10): if it was not them, they can still say so.
  def google_linked(user, google_email)
    @user = user
    @google_email = google_email
    mail(to: user.email_address, subject: I18n.t("mailers.user_mailer.google_linked.subject"), reply_to: REPLY_TO)
  end
end
