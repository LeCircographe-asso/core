# frozen_string_literal: true

# A device (browser, or app installed on the home screen) where an account accepted notifications.
# See docs/development/push_notifications.md.
class PushSubscription < ApplicationRecord
  # The server sends a request to the endpoint, and the endpoint comes from the browser: only the
  # push services of the browsers are accepted, so nobody can make the server call another address.
  PUSH_SERVICES = /\A(
    fcm\.googleapis\.com |                        # Chrome, Android, recent Edge
    ([a-z0-9-]+\.)*push\.apple\.com |             # Safari, iPhone
    ([a-z0-9-]+\.)*push\.services\.mozilla\.com | # Firefox
    ([a-z0-9-]+\.)+notify\.windows\.com           # Edge on Windows
  )\z/x

  belongs_to :user

  validates :endpoint, presence: true, uniqueness: true, length: { maximum: 2_000 }
  validates :p256dh_key, :auth_key, presence: true, length: { maximum: 200 }
  validate :endpoint_is_a_push_service

  # The same device keeps the same endpoint: subscribed again, or used by another account, its row is
  # updated, so a shared phone never receives the notifications of the previous account.
  def self.register(user:, endpoint:, **attributes)
    find_or_initialize_by(endpoint:).tap { |subscription| subscription.update(user:, **attributes) }
  end

  # Open on this server: the switch is on and the VAPID keys are there.
  def self.available?
    FeatureFlag.enabled?(:push_notifications) && Rails.application.config.x.web_push.values_at(:public_key, :private_key).all?(&:present?)
  end

  # One job per device of the relation, e.g. user.push_subscriptions.notify(title:, body:, path:).
  # The text shows on a locked screen: nothing personal in it. `at:` sends it later.
  def self.notify(title:, body:, path:, at: nil)
    return unless available?

    find_each { |device| PushNotificationJob.set(wait_until: at).perform_later(device, title:, body:, path:) }
  end

  private

  def endpoint_is_a_push_service
    uri = URI.parse(endpoint.to_s)
    return if uri.is_a?(URI::HTTPS) && uri.port == 443 && uri.userinfo.nil? && uri.host.to_s.match?(PUSH_SERVICES)

    errors.add(:endpoint, :invalid)
  rescue URI::InvalidURIError
    errors.add(:endpoint, :invalid)
  end
end
