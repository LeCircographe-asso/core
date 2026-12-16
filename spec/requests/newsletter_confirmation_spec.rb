# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Newsletter confirmation", type: :request do
  let(:subscriber) { create(:newsletter_subscriber, :unsubscribed, email: "retour@example.com") }

  def confirmation_path
    mail = NewsletterMailer.confirm(subscriber)
    URI(mail.text_part.body.to_s[%r{https?://\S+/newsletter/confirm/\S+}]).request_uri
  end

  it "subscribes again from the link in the email, once" do
    path = confirmation_path

    get path
    expect(subscriber.reload).to be_subscribed
    expect(flash[:notice]).to eq(I18n.t("users.confirm_newsletter.success"))

    subscriber.unsubscribe!
    get path
    expect(subscriber.reload).not_to be_subscribed
    expect(flash[:alert]).to eq(I18n.t("users.confirm_newsletter.invalid_token_alert"))
  end

  it "refuses a made-up link" do
    get newsletter_confirm_path(token: "nope")

    expect(response).to redirect_to(root_path)
    expect(subscriber.reload).not_to be_subscribed
  end
end
