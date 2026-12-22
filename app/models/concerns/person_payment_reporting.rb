# frozen_string_literal: true

module PersonPaymentReporting
  extend ActiveSupport::Concern

  def newsletter_subscribed?
    return false if email.blank?

    subscriber = NewsletterSubscriber.find_by(email: email)
    subscriber&.subscribed? || false
  end

  def newsletter_subscribed
    newsletter_subscribed?
  end

  def newsletter_subscribed=(_value)
    # Compatibility writer for legacy forms/factories. Newsletter persistence is handled by NewsletterSubscriber.
  end
end
