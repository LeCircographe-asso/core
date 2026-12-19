# frozen_string_literal: true

require "rails_helper"

RSpec.describe PushNotificationJob do
  let(:subscription) { create(:push_subscription) }
  let(:message) { { title: "Stage", body: "Demain à 19 h", path: "/actualites" } }
  let(:http) { instance_double(Net::HTTP).as_null_object }

  before do
    FeatureFlag.switch!(:push_notifications, enabled: true, by: nil)
    key = WebPush.generate_key
    allow(Rails.application.config.x).to receive(:web_push)
      .and_return(subject: "mailto:test@example.com", public_key: key.public_key, private_key: key.private_key)
  end

  def answer(klass, code)
    allow(Net::HTTP).to receive(:new).and_return(http)
    allow(http).to receive(:request).and_return(klass.new("1.1", code, "").tap { |response| allow(response).to receive(:body).and_return("") })
  end

  it "sends an encrypted, signed message to the push service of the device" do
    answer(Net::HTTPCreated, "201")

    described_class.perform_now(subscription, **message)

    expect(Net::HTTP).to have_received(:new).with("fcm.googleapis.com", 443)
    expect(http).to have_received(:request) do |request|
      expect(request["Authorization"]).to start_with("vapid t=")
      expect(request["Content-Encoding"]).to eq("aes128gcm")
      expect(request["Ttl"]).to eq("86400")
      expect(request.body).not_to include("Stage")
    end
  end

  it "writes the message in the format read by Safari and by the service worker, with a full address" do
    allow(WebPush).to receive(:payload_send)

    described_class.perform_now(subscription, **message)

    expect(WebPush).to have_received(:payload_send) do |sent|
      expect(JSON.parse(sent[:message])).to eq(
        "web_push" => 8030,
        "notification" => { "title" => "Stage", "body" => "Demain à 19 h", "lang" => "fr", "navigate" => "http://example.com/actualites" }
      )
    end
  end

  it "forgets a device that no longer exists" do
    { Net::HTTPGone => "410", Net::HTTPNotFound => "404" }.each do |klass, code|
      device = create(:push_subscription, updated_at: 2.minutes.ago)
      answer(klass, code)

      described_class.perform_now(device, **message)

      expect(PushSubscription.exists?(device.id)).to be(false), code
    end
  end

  it "gives a device registered seconds ago another chance before forgetting it" do
    answer(Net::HTTPGone, "410")

    expect { described_class.perform_now(subscription, **message) }.to have_enqueued_job(described_class)
    expect(PushSubscription.exists?(subscription.id)).to be(true)
  end

  it "tries again later when the push service is down, and keeps the device" do
    answer(Net::HTTPServiceUnavailable, "503")

    expect { described_class.perform_now(subscription, **message) }.to have_enqueued_job(described_class)
    expect(subscription.reload).to be_persisted
  end

  it "sends nothing when the switch is off" do
    FeatureFlag.switch!(:push_notifications, enabled: false, by: nil)
    allow(WebPush).to receive(:payload_send)

    described_class.perform_now(subscription, **message)

    expect(WebPush).not_to have_received(:payload_send)
  end
end
