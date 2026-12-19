# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Push subscriptions", type: :request do
  let(:user) { create(:user) }
  let(:device) { attributes_for(:push_subscription) }

  before do
    FeatureFlag.switch!(:push_notifications, enabled: true, by: nil)
    allow(Rails.application.config.x).to receive(:web_push).and_return(subject: "mailto:test@example.com", public_key: "public", private_key: "private")
    login_as(user)
  end

  def subscribe = post(push_subscription_path, params: { push_subscription: device })

  it "registers the device of the signed-in account" do
    subscribe

    expect(response).to redirect_to(settings_path)
    expect(user.push_subscriptions.sole).to have_attributes(endpoint: device[:endpoint], auth_key: device[:auth_key])
    get settings_path
    expect(response.body).to include('data-push-subscribed-value="true"')
  end

  it "refuses an address that is not a push service" do
    device[:endpoint] = "https://example.com/abc"

    expect { subscribe }.not_to change(PushSubscription, :count)
    expect(flash[:alert]).to eq(I18n.t("push_subscriptions.create.failed"))
  end

  it "asks to sign in" do
    logout
    subscribe

    expect(response).to redirect_to(new_session_path)
    expect(PushSubscription.count).to eq(0)
  end

  it "sends the test to this device only" do
    subscribe
    create(:push_subscription, user:)

    expect { post test_push_subscription_path }.to have_enqueued_job(PushNotificationJob).once
    expect(PushNotificationJob).to have_been_enqueued.with(PushSubscription.find_by!(endpoint: device[:endpoint]), any_args)
  end

  it "sends no test from a device that is not registered" do
    create(:push_subscription, user:)

    expect { post test_push_subscription_path }.not_to have_enqueued_job(PushNotificationJob)
  end

  it "turns off this device and keeps the others, even when the switch is off" do
    subscribe
    other = create(:push_subscription, user:)
    FeatureFlag.switch!(:push_notifications, enabled: false, by: nil)

    delete push_subscription_path

    expect(user.push_subscriptions).to contain_exactly(other)
  end

  it "forgets the device when its account signs out" do
    subscribe

    expect { delete session_path }.to change(PushSubscription, :count).by(-1)
  end

  it "shows and accepts nothing while the switch is off or the server keys are missing" do
    [
      -> { FeatureFlag.switch!(:push_notifications, enabled: false, by: nil) },
      lambda {
        FeatureFlag.switch!(:push_notifications, enabled: true, by: nil)
        allow(Rails.application.config.x).to receive(:web_push).and_return(public_key: nil, private_key: nil)
      }
    ].each do |close|
      close.call
      get settings_path
      expect(response.body).not_to include("push-heading")
      expect { subscribe }.not_to change(PushSubscription, :count)
    end
  end
end
