# frozen_string_literal: true

namespace :push do
  desc "Print a new VAPID key pair for push notifications (once per environment)"
  task keys: :environment do
    key = WebPush.generate_key

    puts "VAPID_PUBLIC_KEY=#{key.public_key}"
    puts "VAPID_PRIVATE_KEY=#{key.private_key}"
    warn "Development: copy both lines into .env.local. Staging and production: see docs/development/push_notifications.md."
  end
end
