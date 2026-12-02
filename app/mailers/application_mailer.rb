# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  FROM = "Le Circographe <no-reply@lecircographe.fr>"
  REPLY_TO = "contact@lecircographe.fr"

  # Préfixe commun des objets (lot 2, C5) : un seul filtre Gmail « [Le Circographe] » trie tout.
  # Les notifications internes (ContactMailer) portent leur propre étiquette.
  class_attribute :subject_prefix, default: "[Le Circographe]"

  # Sender address per environment: config.action_mailer.default_options (production/staging.rb),
  # never from a local .env file (dev machines carry a personal Gmail there for SMTP testing).
  default from: FROM
  layout "mailer"

  def mail(headers = {}, &)
    headers[:subject] = [ subject_prefix, headers[:subject] ].compact.join(" ") if headers[:subject]
    super
  end

  private

  # Set unsubscribe URL for newsletter emails
  def set_unsubscribe_url
    return if @user&.email.blank?

    subscriber = NewsletterSubscriber.find_by(email: @user.email)
    @unsubscribe_url = newsletter_unsubscribe_url(subscriber.unsubscribe_token) if subscriber&.unsubscribe_token
  end
end
