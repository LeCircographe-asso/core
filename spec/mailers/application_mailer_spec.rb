# frozen_string_literal: true

require "rails_helper"

# The rules every email of the site shares (ApplicationMailer and the mailer layout).
RSpec.describe ApplicationMailer, type: :mailer do
  let(:invite) { I18n.t("mailers.layout.reply_invite") }
  let(:user) { create(:user) }

  it "sends a reply to the team and says so at the end of an email written to a member" do
    mail = PasswordsMailer.reset(user)

    expect(mail.reply_to).to eq([ AssociationProfile.email ])
    expect(mail.subject).not_to include("[")
    expect(CGI.unescapeHTML(mail.html_part.body.decoded)).to include(invite)
    expect(mail.text_part.body.decoded).to include(invite)
  end

  it "does not invite the team to reply to its own notices" do
    message = ContactMessage.create!(name: "Ada Lovelace", email: "ada@example.com", body: "Bonjour", category: "partnership")
    allow(message).to receive(:recipient_email).and_return("contact@example.com")
    mail = ContactMailer.new_message(message)

    expect(mail.reply_to).to eq([ "ada@example.com" ])
    expect(CGI.unescapeHTML(mail.html_part.body.decoded)).not_to include(invite)
  end

  it "leaves room booking emails their own sentence and their own answer address" do
    expect(RoomBookingMailer.invites_reply).to be(false)
    expect(RoomBookingMailer.subject_prefix).to eq("[#{AssociationProfile.name} · Salle]")
  end
end
