# frozen_string_literal: true

# Sends one notification to one device. One job per device: a retry never notifies the others twice.
#
#   user.push_subscriptions.each { |device| PushNotificationJob.perform_later(device, title:, body:, path:) }
class PushNotificationJob < ApplicationJob
  queue_as :default

  # Not delivered within a day (phone switched off): too late to be useful, the push service drops it.
  TIME_TO_LIVE = 1.day.to_i
  # How long a new device may be unknown to its push service.
  SETTLING_TIME = 1.minute
  TIMEOUTS = { open_timeout: 5, ssl_timeout: 5, read_timeout: 5 }.freeze

  # The device was removed while the job waited.
  discard_on ActiveJob::DeserializationError
  # The push service is busy or unreachable: later.
  retry_on WebPush::TooManyRequests, WebPush::PushServiceError,
           Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError,
           wait: :polynomially_longer, attempts: 5

  def perform(subscription, title:, body:, path: "/")
    return unless FeatureFlag.enabled?(:push_notifications)

    WebPush.payload_send(
      endpoint: subscription.endpoint,
      p256dh: subscription.p256dh_key,
      auth: subscription.auth_key,
      message: payload(title:, body:, path:).to_json,
      vapid: Rails.application.config.x.web_push,
      ttl: TIME_TO_LIVE,
      **TIMEOUTS
    )
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription
    # 410 or 404: app removed or notifications turned off in the phone. This address is dead for good,
    # unless it is brand new: Google answers 410 for a few seconds before it knows the device.
    return retry_job(wait: 10.seconds) if subscription.updated_at > SETTLING_TIME.ago

    subscription.destroy!
  end

  private

  # "Declarative Web Push" format: Safari 18.4+ shows it by itself, every other browser hands it to
  # app/views/pwa/service-worker.js, which reads the same fields.
  def payload(title:, body:, path:)
    {
      web_push: 8030,
      notification: { title:, body:, lang: "fr", navigate: absolute_url(path) }
    }
  end

  # A job has no request to take the host from: the one of the emails.
  def absolute_url(path)
    root = Rails.application.routes.url_helpers.root_url(**Rails.application.config.action_mailer.default_url_options.to_h)
    URI.join(root, path).to_s
  end
end
