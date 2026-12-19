# frozen_string_literal: true

require "rails_helper"

RSpec.describe PushSubscription do
  it "accepts the push services of the browsers" do
    %w[
      https://fcm.googleapis.com/fcm/send/abc
      https://web.push.apple.com/abc
      https://updates.push.services.mozilla.com/wpush/v2/abc
      https://wns2-par02p.notify.windows.com/w/?token=abc
    ].each { |endpoint| expect(build(:push_subscription, endpoint:)).to be_valid, endpoint }
  end

  it "refuses any other address, so the server cannot be sent elsewhere" do
    [
      "http://fcm.googleapis.com/abc", "https://localhost/abc", "https://169.254.169.254/latest",
      "https://fcm.googleapis.com.example.com/abc", "https://example.com/fcm.googleapis.com",
      "https://evilpush.apple.com/abc", "https://fcm.googleapis.com:8443/abc",
      "https://fcm.googleapis.com@example.com/abc", "https://example.com/\nhttps://fcm.googleapis.com", "not a url", nil
    ].each { |endpoint| expect(build(:push_subscription, endpoint:)).not_to be_valid, endpoint.inspect }
  end

  it "moves a device to the account that uses it now" do
    former = create(:push_subscription)
    user = create(:user)

    described_class.register(user:, endpoint: former.endpoint, p256dh_key: "new", auth_key: "new")

    expect(described_class.all).to contain_exactly(have_attributes(id: former.id, user:, p256dh_key: "new"))
  end

  it "goes with the account when it is closed" do
    user = create(:push_subscription).user

    expect { user.archive! }.to change(described_class, :count).by(-1)
  end
end
