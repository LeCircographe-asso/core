# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  REPLY_TO = AssociationProfile.email

  # No prefix by default: the sender's name already says who writes. A mailer whose subjects must be
  # told apart in the team's inbox sets its own (RoomBookingMailer).
  class_attribute :subject_prefix, default: nil
  # The layout ends with "a question? just reply": true for every email written to a person outside the
  # team. Internal notices and mailers with their own wording switch it off.
  class_attribute :invites_reply, default: true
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
    @invites_reply = invites_reply
    # One rule for every email: a reply reaches the team, whatever address the environment sends from
    # (staging sends from a personal one). A mailer that needs another answer address passes its own.
    # Not a class-level `default`: it would freeze the sender of the moment the class loads.
    headers = { reply_to: REPLY_TO }.merge(headers)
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
