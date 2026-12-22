# frozen_string_literal: true

require "rails_helper"

RSpec.describe PasswordsMailer, type: :mailer do
  let(:person) { build(:person) }
  let(:user)   { build(:user, person: person) }

  describe "#reset" do
    subject(:mail) { described_class.reset(user) }

    it "est envoyé à l'utilisateur" do
      expect(mail.to).to eq([ user.email_address ])
    end

    it "a le bon sujet" do
      expect(mail.subject).to eq(I18n.t("mailers.passwords_mailer.reset.subject"))
    end

    it "fait arriver une réponse à l'équipe, comme tous les mails" do
      expect(mail.reply_to).to eq([ AssociationProfile.email ])
    end

    it "invite à répondre ou à passer par la page contact du site" do
      expect(mail.html_part.body.decoded).to include("/contact", I18n.t("mailers.security_contact.not_you").gsub("'", "&#39;"))
      expect(mail.text_part.body.decoded).to include("/contact")
    end
  end

  describe "#changed" do
    subject(:mail) { described_class.changed(user) }

    # Régression : la clé FR manquait, le job levait I18n::MissingTranslationData
    # et l'alerte de sécurité ne partait jamais.
    it "a un sujet traduit dans chaque langue" do
      I18n.available_locales.each do |locale|
        I18n.with_locale(locale) do
          expect(described_class.changed(user).subject).to eq("#{I18n.t("mailers.passwords_mailer.changed.subject", raise: true)}")
        end
      end
    end

    it "est envoyé à l'utilisateur" do
      expect(mail.to).to eq([ user.email_address ])
    end

    it "fait arriver une réponse à l'équipe, comme tous les mails" do
      expect(mail.reply_to).to eq([ AssociationProfile.email ])
    end
  end
end
