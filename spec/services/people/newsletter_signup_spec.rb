# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::NewsletterSignup do
  def signup(email) = described_class.new(email: email, source: "web").call

  let(:answer) { I18n.t("users.newsletter_signup.success") }

  it "keeps a new address waiting, linked to its person, and emails it to confirm" do
    person = create(:person, email: "new@example.com")

    expect { expect(signup("  NEW@EXAMPLE.COM  ")).to have_attributes(success?: true, message: answer) }
      .to have_enqueued_mail(NewsletterMailer, :confirm)

    expect(NewsletterSubscriber.find_by!(email: "new@example.com")).to have_attributes(subscribed: false, source: "web", person: person)
    expect(NewsletterSubscriber.subscribed).to be_empty
  end

  it "sends the email again, without a second record, when asked twice" do
    signup("new@example.com")

    expect { signup("new@example.com") }.to have_enqueued_mail(NewsletterMailer, :confirm).and not_change(NewsletterSubscriber, :count)
  end

  it "asks for a valid address when it has no domain ending" do
    expect(signup("lea@gmail")).to have_attributes(success?: false, message: I18n.t("users.newsletter_signup.email_blank_alert"))
  end

  # The same answer every time: the form must not tell who is already on the list.
  it "changes nothing and sends nothing when already subscribed" do
    subscriber = create(:newsletter_subscriber, :subscribed, email: "existing@example.com")

    expect { expect(signup(subscriber.email)).to have_attributes(success?: true, message: answer) }
      .not_to have_enqueued_mail(NewsletterMailer)
    expect(subscriber.reload).to be_subscribed
  end

  it "asks by email to confirm when unsubscribed, and waits for it" do
    subscriber = create(:newsletter_subscriber, :unsubscribed, email: "unsubbed@example.com")

    expect { expect(signup(subscriber.email)).to have_attributes(success?: true, message: answer) }
      .to have_enqueued_mail(NewsletterMailer, :confirm).with(subscriber)
    expect(subscriber.reload).not_to be_subscribed
  end
end
