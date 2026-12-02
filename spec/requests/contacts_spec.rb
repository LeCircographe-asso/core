# frozen_string_literal: true

require "rails_helper"

# Public contact form (lot 2, C1–C4): every message is stored, then the team is notified.
RSpec.describe "Contacts", type: :request do
  let(:params) { { name: "Jane Doe", email: " Jane@Example.com ", category: "partnership", message: "Un projet commun ?" } }

  around do |example|
    keys = %w[CONTACT_EMAIL_GENERAL CONTACT_EMAIL_PARTNERSHIP CONTACT_EMAIL_CREATIVE_HOSTING CONTACT_EMAIL_RESIDENCE]
    previous = keys.index_with { |key| ENV.fetch(key, nil) }
    keys.each { |key| ENV.delete(key) }
    ENV["CONTACT_EMAIL_GENERAL"] = "general@example.com"
    example.run
  ensure
    previous.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
  end

  it "stores the message, links the matching record and notifies the team" do
    person = create(:person, email: "jane@example.com")

    expect { post submit_contact_path, params: params, as: :turbo_stream }
      .to change(ContactMessage, :count).by(1).and have_enqueued_mail(ContactMailer, :new_message)

    message = ContactMessage.last
    expect(message).to have_attributes(email: "jane@example.com", category: "partnership", body: "Un projet commun ?",
                                       person: person, status: "pending")
    expect(message.recipient_email).to eq("general@example.com")
    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "routes to the category inbox when configured, legacy residence included" do
    ENV["CONTACT_EMAIL_CREATIVE_HOSTING"] = "hosting@example.com"

    post submit_contact_path, params: params.merge(category: "residence"), as: :turbo_stream

    expect(ContactMessage.last).to have_attributes(category: "creative_hosting", recipient_email: "hosting@example.com")
  end

  it "keeps the message in the admin inbox when no inbox is configured" do
    ENV.delete("CONTACT_EMAIL_GENERAL")

    expect { post submit_contact_path, params: params, as: :turbo_stream }
      .to change(ContactMessage, :count).by(1)
      .and not_have_enqueued_mail(ContactMailer, :new_message)

    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "keeps a single stored message and answers success when the notification cannot be enqueued" do
    allow(ContactMailer).to receive(:new_message).and_return(instance_double(ActionMailer::MessageDelivery, deliver_later: false))

    expect { post submit_contact_path, params: params, as: :turbo_stream }.to change(ContactMessage, :count).by(1)

    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "shows validation errors in the flash frame and stores nothing" do
    expect do
      post submit_contact_path, params: params.merge(email: "not-an-email", message: ""), as: :turbo_stream
    end.not_to change(ContactMessage, :count)

    expect(response.body).to include(%(target="#{ProfileSectionDomIds::FLASH_FRAME}"))
  end

  it "fakes success for bots that fill the honeypot" do
    expect do
      post submit_contact_path, params: params.merge(website: "http://spam.example"), as: :turbo_stream
    end.not_to change(ContactMessage, :count)

    expect(response.body).to include(I18n.t("contacts.create.success_title"))
  end

  it "redirects the HTML format to the contact page" do
    post submit_contact_path, params: params

    expect(response).to redirect_to(contact_path)
  end

  it "prefills the form for a signed-in member" do
    user = create(:user, person: create(:person, first_name: "Ada", last_name: "Lovelace"))
    login_as(user)

    get contact_path

    expect(response.body).to include('value="Ada Lovelace"', %(value="#{user.email_address}"))
  end
end
