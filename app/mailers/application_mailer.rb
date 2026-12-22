# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  REPLY_TO = AssociationProfile.email

  # Préfixe commun des objets (lot 2, C5) : un seul filtre Gmail « [Nom de l'association] » trie tout.
  # Les notifications internes (ContactMailer) portent leur propre étiquette.
  class_attribute :subject_prefix, default: "[#{AssociationProfile.name}]"
  helper_method :association
  helper MailerHelper

  # No `default from:` here: it would win over config.action_mailer.default_options, where each
  # environment sets its sender (config/application.rb, overridden in staging.rb and production.rb).
  layout "mailer"

  # The subject is also the title shown at the top of the email; a mailer can set @email_title to another one.
  def mail(headers = {}, &)
    # Which email this is, for MailAudienceGuard (production opens its recipients step by step).
    self.headers[MailAudienceGuard::KIND_HEADER] = "#{mailer_name}##{action_name}"
    @email_title ||= headers[:subject]
    headers[:subject] = [ subject_prefix, headers[:subject] ].compact.join(" ") if headers[:subject]
    super
  end

  private

  def association = AssociationProfile

  # Set unsubscribe URL for newsletter emails
  def set_unsubscribe_url
    return if @user&.email.blank?

    subscriber = NewsletterSubscriber.find_by(email: @user.email)
    @unsubscribe_url = newsletter_unsubscribe_url(subscriber.unsubscribe_token) if subscriber&.unsubscribe_token
  end
end
