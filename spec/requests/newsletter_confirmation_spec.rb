# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Newsletter confirmation", type: :request do
  def confirmation_path(email)
    mail = NewsletterMailer.confirm(email)
    URI(mail.text_part.body.to_s[%r{https?://\S+/newsletter/confirm/\S+}]).request_uri
  end

  context "with a new address" do
    let(:path) { confirmation_path("nouvelle@example.com") }

    it "shows a button and subscribes nobody on the link alone" do
      expect { get path }.not_to change(NewsletterSubscriber, :count)

      expect(response).to have_http_status(:success)
      expect(response.body).to include("nouvelle@example.com", I18n.t("users.newsletter_confirmation.button"))
    end

    it "subscribes on the button, linked to the person who has this address" do
      person = create(:person, email: "nouvelle@example.com")

      expect { post path }.to change(NewsletterSubscriber, :count).by(1)

      expect(NewsletterSubscriber.last).to have_attributes(email: "nouvelle@example.com", subscribed: true, source: "web", person: person)
      expect(flash[:notice]).to eq(I18n.t("users.confirm_newsletter.success"))
    end

    it "changes nothing the second time, and no longer works after an unsubscription" do
      post path
      expect { post path }.not_to change(NewsletterSubscriber, :count)
      expect(flash[:notice]).to eq(I18n.t("users.confirm_newsletter.success"))

      NewsletterSubscriber.last.unsubscribe!
      post path
      expect(NewsletterSubscriber.last).not_to be_subscribed
      expect(flash[:alert]).to eq(I18n.t("users.confirm_newsletter.invalid_token_alert"))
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
