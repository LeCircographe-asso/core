# frozen_string_literal: true

# Tag `:push_notifications`: the switch is on and the server has its keys.
RSpec.configure do |config|
  config.before(:each, :push_notifications) do
    key = WebPush.generate_key
    allow(Rails.application.config.x).to receive(:web_push)
      .and_return(subject: "mailto:test@example.com", public_key: key.public_key, private_key: key.private_key)
    FeatureFlag.switch!(:push_notifications, enabled: true, by: nil)
  end
end
