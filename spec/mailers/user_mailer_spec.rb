# frozen_string_literal: true

require "rails_helper"

RSpec.describe UserMailer, type: :mailer do
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  let(:person) { build(:person) }
  let(:user)   { build(:user, person: person) }

  describe "#welcome_email" do
    subject(:mail) { described_class.welcome_email(user) }

    it "est envoyé à l'utilisateur" do
      expect(mail.to).to eq([ user.email_address ])
    end

    it "a le bon sujet" do
      expect(mail.subject).to eq("[Le Circographe] #{I18n.t("mailers.user_mailer.welcome_email.subject")}")
    end

    it "répond vers contact@lecircographe.fr" do
      expect(mail.reply_to).to eq([ "contact@lecircographe.fr" ])
    end

    it "renders translated html and text parts without missing keys" do
      [ mail.html_part, mail.text_part ].each do |part|
        body = part.body.decoded
        expect(body).to include(I18n.t("mailers.user_mailer.welcome_email.subject"))
        expect(body).not_to match(/translation missing|class="translation_missing"/i)
      end
    end

    it "points to the membership page when the person has no membership" do
      expect(mail.html_part.body.decoded).to include(Rails.application.routes.url_helpers.adhesion_url(host: "example.com"))
    end

    context "when the person has an active membership" do
      let(:person) { create(:person, member_number: "26C042") }
      let(:user) { create(:user, person: person) }

      before { create(:membership, person: person, membership_type: create(:membership_type, name: "Cirque")) }

      it "summarizes the membership and member number" do
        body = mail.text_part.body.decoded
        expect(body).to include("Cirque")
        expect(body).to include("26C042")
      end
    end
  end

  describe "#welcome_by_admin" do
    subject(:mail) { described_class.welcome_by_admin(user, "https://example.com/reset") }

    it "est envoyé à l'utilisateur" do
      expect(mail.to).to eq([ user.email_address ])
    end

    it "a le bon sujet" do
      expect(mail.subject).to eq("[Le Circographe] #{I18n.t("mailers.user_mailer.welcome_by_admin.subject")}")
    end

    it "inclut l'url de reset dans le corps" do
      expect(mail.html_part.body.decoded).to include("https://example.com/reset")
      expect(mail.text_part.body.decoded).to include("https://example.com/reset")
    end

    it "répond vers contact@lecircographe.fr" do
      expect(mail.reply_to).to eq([ "contact@lecircographe.fr" ])
    end
  end

  describe "#email_change_verification" do
    subject(:mail) { described_class.email_change_verification(user, "new@example.com", "123456") }

    it "est envoyé à la nouvelle adresse" do
      expect(mail.to).to eq([ "new@example.com" ])
    end

    it "a le bon sujet" do
      expect(mail.subject).to eq("[Le Circographe] #{I18n.t("mailers.user_mailer.email_change_verification.subject")}")
    end

    it "inclut le code de vérification dans le corps" do
      expect(mail.html_part.body.decoded).to include("123456")
    end

    it "n'a pas de reply_to (mail de sécurité) mais renvoie vers la page contact" do
      expect(mail.reply_to).to be_nil
      expect(mail.text_part.body.decoded).to include("/contact")
    end
  end

  describe "#login_email_changed" do
    it "lets the previous address reply to the team, as its text invites" do
      user = create(:user, email_address: "new@example.com")

      mail = described_class.login_email_changed(user, "old@example.com")

      expect(mail.to).to eq([ "old@example.com" ])
      expect(mail.reply_to).to eq([ "contact@lecircographe.fr" ])
      expect(mail.from).to eq([ "no-reply@lecircographe.fr" ])
    end

    it "says who changed it: the team, or the member from their account page" do
      user = create(:user, email_address: "new@example.com")

      by_staff = described_class.login_email_changed(user, "old@example.com").text_part.body.decoded
      by_self = described_class.login_email_changed(user, "old@example.com", by_staff: false).text_part.body.decoded

      expect(by_staff).to include("par l'équipe de l'association")
      expect(by_self).to include("depuis ton espace", "Tes autres appareils ont été déconnectés")
    end
  end

  describe "#google_linked" do
    it "tells the account that Google was linked, and lets it reply to the team" do
      user = create(:user, email_address: "lea@example.com")

      mail = described_class.google_linked(user, "lea.perso@gmail.com")

      expect(mail.to).to eq([ "lea@example.com" ])
      expect(mail.reply_to).to eq([ "contact@lecircographe.fr" ])
      expect(mail.text_part.body.decoded).to include("lea.perso@gmail.com", "Continuer avec Google")
    end
  end

  describe "#membership_expiration_reminder" do
    # Pas de User : le rappel doit partir vers la Person, même sans compte web.
    let(:person) { create(:person, first_name: "Ada", last_name: "Lovelace") }
    let(:membership) { create(:membership, person: person, started_at: Date.new(2025, 11, 3), ended_at: Date.new(2026, 11, 2), status: :active) }

    before { travel_to Time.zone.local(2026, 10, 3, 8) }

    it "écrit à la personne avec la date de fin de l'adhésion" do
      mail = described_class.membership_expiration_reminder(membership)

      expect(mail.to).to eq([ person.email ])
      expect(mail.subject).to eq("[Le Circographe] #{I18n.t("mailers.user_mailer.membership_expiration_reminder.subject")}")
      [ mail.html_part, mail.text_part ].each do |part|
        expect(part.decoded.force_encoding("UTF-8")).to include("Ada Lovelace", "2 novembre 2026", "/adhesion")
      end
    end

    it "sends nothing when the membership was replaced or extended, or the address erased, since the planning" do
      null_mail = ->(record) { described_class.membership_expiration_reminder(record).message.is_a?(ActionMailer::Base::NullMail) }

      membership.update!(status: :inactive)
      expect(null_mail.(membership)).to be(true)

      membership.update!(status: :active, ended_at: Date.new(2027, 11, 2))
      expect(null_mail.(membership)).to be(true)

      membership.update!(ended_at: Date.new(2026, 11, 2))
      person.update!(email: nil)
      expect(null_mail.(membership.reload)).to be(true)
    end

    it "does not fail when the membership was deleted since the planning" do
      described_class.membership_expiration_reminder(membership).deliver_later
      membership.delete

      expect { perform_enqueued_jobs }.not_to raise_error
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "répond vers contact@lecircographe.fr" do
      mail = described_class.membership_expiration_reminder(membership)

      expect(mail.reply_to).to eq([ "contact@lecircographe.fr" ])
    end
  end
end
