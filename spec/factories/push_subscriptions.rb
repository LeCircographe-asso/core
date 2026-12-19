# frozen_string_literal: true

FactoryBot.define do
  factory :push_subscription do
    user
    sequence(:endpoint) { |n| "https://fcm.googleapis.com/fcm/send/device-#{n}" }
    # Real keys, so the message can be encrypted: p256dh is a public key, auth 16 random bytes.
    p256dh_key { WebPush.generate_key.public_key }
    auth_key { Base64.urlsafe_encode64(SecureRandom.random_bytes(16)) }
  end
end
