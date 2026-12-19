# frozen_string_literal: true

require "rails_helper"

RSpec.describe RoomBookingMailer do
  let(:booking) do
    create(:room_booking, status: :confirmed, daily_start_time: "10:00", daily_end_time: "18:00", participants_count: 6,
                          technical_needs: "Trapèze fixe")
  end

  def deliver(status) = described_class.with(room_booking: booking).public_send(status)

  it "writes to the requester, who replies to the team" do
    mail = deliver(:confirmed)

    expect(mail.to).to eq([ booking.contact_email ])
    expect(mail.reply_to).to eq([ AssociationProfile.email ])
    expect(mail.subject).to eq("[Le Circographe · Salle] Réservation confirmée : Cie du Vent")
  end

  it "adds the team's note, escaped in HTML and as typed in text" do
    mail = described_class.with(room_booking: booking, note: "Clé & badge <b>ici</b>\nÀ bientôt").confirmed

    expect(mail.html_part.body.decoded).to include(CGI.escapeHTML("Un mot de l'équipe"), "Clé &amp; badge &lt;b&gt;ici&lt;/b&gt;")
    expect(mail.text_part.body.decoded).to include("Clé & badge <b>ici</b>\nÀ bientôt")
    expect(deliver(:confirmed).text_part.body.decoded).not_to include("Un mot de l'équipe")
  end

  it "replies to the address that received the request" do
    booking.update!(contact_message: ContactMessage.create!(name: "Ada", email: "ada@example.com", category: "creative_hosting", body: "Projet"))
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CONTACT_EMAIL_CREATIVE_HOSTING").and_return("salle@example.org")

    expect(deliver(:received).reply_to).to eq([ "salle@example.org" ])
  end

  it "confirms the dates, hours, needs and venue address" do
    text = deliver(:confirmed).text_part.body.decoded

    expect(text).to include("Bonjour Ada Lovelace", "la salle est réservée", "10:00 – 18:00", "Trapèze fixe", AssociationProfile.address)
  end

  it "keeps a declined or cancelled email short: dates only, no venue" do
    %i[declined cancelled].each do |status|
      text = deliver(status).text_part.body.decoded

      expect(text).to include(I18n.t("room_bookings.date_range", from: I18n.l(booking.starts_on, format: :long), to: I18n.l(booking.ends_on, format: :long)))
      expect(text).not_to include("Trapèze fixe", AssociationProfile.address)
    end
  end

  it "has a subject and text for every requester email" do
    RoomBooking::REQUESTER_EMAIL_STATUSES.each do |status|
      mail = deliver(status)

      expect(mail.subject).to include("Cie du Vent")
      expect(mail.html_part.body.decoded).to include(I18n.t("mailers.room_booking_mailer.reply"))
    end
  end
end
