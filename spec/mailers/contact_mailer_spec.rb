# frozen_string_literal: true

require "rails_helper"

RSpec.describe ContactMailer, type: :mailer do
  describe "#new_message" do
    let(:message) do
      ContactMessage.create!(name: "Ada Lovelace", email: "ada@example.com", body: "Bonjour", category: "partnership")
    end

    before { allow(message).to receive(:recipient_email).and_return("contact+partenariat@example.com") }

    it "tags the subject for Gmail filters and lets the team reply to the visitor" do
      mail = described_class.new_message(message)

      expect(mail.subject).to eq("[Contact · #{I18n.t('contact_messages.categories.partnership')}] Ada Lovelace")
      expect(mail.to).to eq([ "contact+partenariat@example.com" ])
      expect(mail.reply_to).to eq([ "ada@example.com" ])
      expect(mail.html_part.body.decoded).to include("Bonjour", "/admin/contact_messages/#{message.id}")
    end
  end
end
