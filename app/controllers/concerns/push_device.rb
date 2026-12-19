# frozen_string_literal: true

# The push subscription of the device in use, known by a signed cookie. On iPhone the installed app
# has its own cookies, apart from Safari: each is its own device.
module PushDevice
  extend ActiveSupport::Concern

  included do
    helper_method :current_push_subscription, :push_notifications_available?
  end

  private

  def push_notifications_available?
    FeatureFlag.enabled?(:push_notifications) && Rails.application.config.x.web_push.values_at(:public_key, :private_key).all?(&:present?)
  end

  # Nil when this device was last subscribed by another account.
  def current_push_subscription
    return unless Current.user && cookies.signed[:push_subscription_id]

    Current.user.push_subscriptions.find_by(id: cookies.signed[:push_subscription_id])
  end

  # Signing out counts: a shared computer must not go on showing this account's notifications.
  # A session ended by inactivity does not, otherwise staff would lose them after 15 minutes.
  def forget_push_subscription
    current_push_subscription&.destroy
    cookies.delete(:push_subscription_id, **Authentication::SESSION_COOKIE_OPTS)
  end
end
