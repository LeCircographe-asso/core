# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::NewsletterSignup do
  describe "#call" do
    context "when creating a new subscriber" do
      let(:email) { "new@example.com" }

      it "creates a new subscriber with source web" do
        result = described_class.new(email: email, source: "web").call

        expect(result.success?).to be true
        expect(result.message).to eq(I18n.t("users.newsletter_signup.success"))

        subscriber = NewsletterSubscriber.find_by(email: email)
        expect(subscriber).to be_present
        expect(subscriber.subscribed).to be true
        expect(subscriber.source).to eq("web")
      end

      it "normalizes email" do
        described_class.new(email: "  NEW@EXAMPLE.COM  ", source: "web").call

        subscriber = NewsletterSubscriber.find_by(email: "new@example.com")
        expect(subscriber).to be_present
      end

      context "when person exists with matching email" do
        let(:auto_link_email) { "autolink@example.com" }
        let!(:person) { create(:person, email: auto_link_email) }

        it "auto-links subscriber to existing person" do
          result = described_class.new(email: auto_link_email, source: "web").call

          expect(result.success?).to be true

          subscriber = NewsletterSubscriber.find_by(email: auto_link_email)
          expect(subscriber.person).to eq(person)
        end
      end

      context "when person does not exist" do
        it "creates subscriber without person" do
          result = described_class.new(email: email, source: "web").call

          expect(result.success?).to be true

          subscriber = NewsletterSubscriber.find_by(email: email)
          expect(subscriber.person).to be_nil
        end
      end
    end

    it "asks for a valid address when it has no domain ending" do
      result = described_class.new(email: "lea@gmail", source: "web").call

      expect(result).to have_attributes(success?: false, message: I18n.t("users.newsletter_signup.email_blank_alert"))
    end

    # The same answer every time: the form must not tell who is already on the list.
    context "when subscriber already exists" do
      let(:new_address_message) { described_class.new(email: "someone@example.com", source: "web").call.message }

      it "changes nothing when subscribed" do
        subscriber = create(:newsletter_subscriber, :subscribed, email: "existing@example.com")

        expect { expect(described_class.new(email: subscriber.email).call).to have_attributes(success?: true, message: new_address_message) }
          .not_to have_enqueued_mail(NewsletterMailer)
        expect(subscriber.reload).to be_subscribed
      end

      it "asks by email to confirm when unsubscribed, and waits for it" do
        subscriber = create(:newsletter_subscriber, :unsubscribed, email: "unsubbed@example.com")

        expect { expect(described_class.new(email: subscriber.email).call).to have_attributes(success?: true, message: new_address_message) }
          .to have_enqueued_mail(NewsletterMailer, :confirm).with(subscriber)
        expect(subscriber.reload).not_to be_subscribed
      end
    end
  end
end
