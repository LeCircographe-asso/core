# frozen_string_literal: true

# VAPID key pair: how Apple, Google and Mozilla recognise this server (docs/development/push_notifications.md).
# One pair per environment, made once with `bin/rails push:keys`. Changing it cuts every subscribed device.
# Without keys the app works and the notifications card stays hidden.
Rails.application.config.x.web_push = {
  # Who to contact about what this server sends; Apple refuses an invalid address.
  subject: "mailto:#{Rails.application.config.x.association[:email]}",
  public_key: ENV["VAPID_PUBLIC_KEY"].presence || Rails.application.credentials.dig(:vapid, Rails.env.to_sym, :public_key),
  private_key: ENV["VAPID_PRIVATE_KEY"].presence || Rails.application.credentials.dig(:vapid, Rails.env.to_sym, :private_key)
}
