# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Newsletter unsubscription by link", type: :request do
  let(:subscriber) { create(:newsletter_subscriber, :subscribed) }

  it "shows a button without signing in, and unsubscribes nobody on the link alone" do
    get newsletter_unsubscribe_path(token: subscriber.unsubscribe_token)

    expect(response).to have_http_status(:success)
    expect(response.body).to include(subscriber.email, I18n.t("users.newsletter_unsubscription.button"))
    expect(subscriber.reload).to be_subscribed
  end

  it "unsubscribes on the button" do
    post newsletter_unsubscribe_path(token: subscriber.unsubscribe_token)

    expect(response).to redirect_to(page_path("newsletter_unsubscribe_success"))
    expect(subscriber.reload).not_to be_subscribed
  end

  it "redirects a made-up link to the home page with an alert" do
    get newsletter_unsubscribe_path(token: "does-not-exist")
    expect(response).to redirect_to(root_path)
    expect(flash[:alert]).to be_present

    post newsletter_unsubscribe_path(token: "does-not-exist")
    expect(response).to redirect_to(root_path)
  end
end
