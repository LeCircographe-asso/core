# frozen_string_literal: true

class UserMailer < ApplicationMailer
  def welcome_by_admin(user, reset_password_url)
    @user = user
    @reset_password_url = reset_password_url
    @url = root_url
    @membership = user.person&.current_membership
    set_unsubscribe_url
    mail(
      to: @user.email_address,
      subject: I18n.t("mailers.user_mailer.welcome_by_admin.subject"),
      reply_to: "contact@lecircographe.fr"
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
      reply_to: "contact@lecircographe.fr"
    )
  end

  # Adressé à la Person (pas au User) : un adhérent n'a pas forcément de compte web.
  def membership_expiration_reminder(membership)
    @person = membership.person
    @end_date = membership.ended_at
    @url = root_url
    mail(
      to: @person.email,
      subject: I18n.t("mailers.user_mailer.membership_expiration_reminder.subject"),
      reply_to: "contact@lecircographe.fr"
    )
  end

  # Notification à l'équipe d'un message déjà enregistré (ContactMessage) ; « répondre » écrit au visiteur.
  def contact_email(contact_message)
    @name = contact_message.name
    @email = contact_message.email
    @message = contact_message.body
    @category = contact_message.category
    @category_label = contact_category_label(@category)
    @submitted_at = contact_message.created_at
    mail(
      to: contact_message.recipient_email,
      subject: "#{contact_filter_tag(@category)} #{I18n.t("mailers.user_mailer.contact_email.subject", category_label: @category_label)}",
      reply_to: @email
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

  # Prévient l'ancienne adresse qu'un admin a changé l'email de connexion du compte.
  def login_email_changed(user, previous_email)
    @user = user
    @new_email = user.email_address

    mail(to: previous_email, subject: I18n.t("mailers.user_mailer.login_email_changed.subject"))
  end

  private

  # Tag stable et non traduit en tête d'objet : sert de critère aux filtres Gmail
  # (tous les messages arrivent sur la même boîte, le libellé se fait sur ce tag).
  # Ne pas le modifier sans mettre à jour les filtres de la boîte de réception.
  def contact_filter_tag(category)
    "[contact-#{category.to_s.parameterize}]"
  end

  def contact_category_label(category)
    I18n.t(
      "mailers.user_mailer.contact_email.category_labels.#{category}",
      default: category.to_s.tr("_", " ").capitalize
    )
  end
end
