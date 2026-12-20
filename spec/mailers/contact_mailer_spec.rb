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

    # Les filtres de la boîte Gmail reposent sur ces textes (docs/mailers/mailjet.md).
    it "keeps the exact tags the Gmail filters rely on" do
      subjects = ContactMessage::CATEGORIES.index_with do |category|
        described_class.new_message(message.tap { it.category = category }).subject
      end

      expect(subjects).to eq(
        "general" => "[Contact · Question générale] Ada Lovelace",
        "technical" => "[Contact · Technique / accès] Ada Lovelace",
        "creative_hosting" => "[Contact · Temps d’accueil en création] Ada Lovelace",
        "partnership" => "[Contact · Partenariat] Ada Lovelace"
      )
    end

    it "adds the room request details when there is one" do
      booking = create(:room_booking, contact_message: message, daily_start_time: "10:00", daily_end_time: "18:00")

      mail = described_class.new_message(message.reload)

      [ mail.html_part, mail.text_part ].each do |part|
        expect(part.body.decoded.force_encoding("UTF-8")).to include("Cie du Vent", "10:00 – 18:00", "/admin/room_bookings/#{booking.id}")
        expect(part.body.decoded).not_to include("/admin/contact_messages/")
      end
    end
  end
end
