# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Newsletter confirmation", type: :request do
  # The link of the email the footer form sends to this address.
  def confirmation_path(email)
    People::NewsletterSignup.new(email: email).call
    mail = NewsletterMailer.confirm(NewsletterSubscriber.find_by!(email: email))
    URI(mail.text_part.body.to_s[%r{https?://\S+/newsletter/confirm/\S+}]).request_uri
  end

  context "with a new address" do
    let(:path) { confirmation_path("nouvelle@example.com") }

    it "shows a button and subscribes nobody on the link alone" do
      get path

      expect(NewsletterSubscriber.subscribed).to be_empty

      expect(response).to have_http_status(:success)
      expect(response.body).to include("nouvelle@example.com", I18n.t("users.newsletter_confirmation.button"))
    end

    it "subscribes on the button, linked to the person who has this address" do
      person = create(:person, email: "nouvelle@example.com")

      expect { post path }.to change(NewsletterSubscriber.subscribed, :count).by(1)

      expect(NewsletterSubscriber.last).to have_attributes(email: "nouvelle@example.com", subscribed: true, source: "web", person: person)
      expect(flash[:notice]).to eq(I18n.t("users.confirm_newsletter.success"))
    end

    it "works once: not again after an unsubscription" do
      post path
      NewsletterSubscriber.last.unsubscribe!

      post path
      expect(NewsletterSubscriber.last).not_to be_subscribed
      expect(flash[:alert]).to eq(I18n.t("users.confirm_newsletter.invalid_token_alert"))
    end

    it "carries the person's own unsubscribe link in the email, which also cancels the request" do
      path
      subscriber = NewsletterSubscriber.last
      mail = NewsletterMailer.confirm(subscriber)
      expect(mail.text_part.body.to_s).to include(newsletter_unsubscribe_path(token: subscriber.unsubscribe_token))
      expect(mail.html_part.body.to_s).to include(newsletter_unsubscribe_path(token: subscriber.unsubscribe_token))

      post newsletter_unsubscribe_path(token: subscriber.unsubscribe_token)
      post path
      expect(subscriber.reload).not_to be_subscribed
    end
  end

  context "with an address that had unsubscribed" do
    let(:subscriber) { create(:newsletter_subscriber, :unsubscribed, email: "retour@example.com") }

    it "subscribes again on the button, once" do
      path = confirmation_path(subscriber.email)

      get path
      expect(subscriber.reload).not_to be_subscribed

      post path
      expect(subscriber.reload).to be_subscribed
      expect(flash[:notice]).to eq(I18n.t("users.confirm_newsletter.success"))

      subscriber.unsubscribe!
      post path
      expect(subscriber.reload).not_to be_subscribed
      expect(flash[:alert]).to eq(I18n.t("users.confirm_newsletter.invalid_token_alert"))
    end
  end

  it "offers the footer form to visitors, and their settings to signed-in members" do
    get root_path
    expect(response.body).to include(newsletter_signup_path)

    login_as(create(:user))
    get root_path
    expect(response.body).not_to include(newsletter_signup_path)
    expect(response.body).to include(I18n.t("views.shared.footer.manage_newsletter"))
  end

  it "refuses a made-up link" do
    get newsletter_confirm_path(token: "nope")
    expect(response).to redirect_to(root_path)

    expect { post newsletter_confirm_path(token: "nope") }.not_to change(NewsletterSubscriber, :count)
    expect(response).to redirect_to(root_path)
  end
end
