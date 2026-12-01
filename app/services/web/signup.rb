# frozen_string_literal: true

module Web
  # Inscription publique (docs/domain/happy_path_flows.md §2) : crée la fiche puis envoie le lien
  # d'activation. Mot de passe et consentement se donnent sur la page d'activation, ce qui vérifie l'email.
  # Une fiche existante n'est jamais modifiée depuis ce formulaire anonyme : elle reçoit seulement le lien.
  class Signup
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :first_name, :string
    attribute :last_name, :string
    attribute :email, :string
    attribute :newsletter_subscribed, :boolean, default: false

    validates :first_name, :last_name, presence: true, length: { maximum: 100 }
    validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }

    def save
      return false unless valid?

      person = Person.active.find_by(email: normalized_email) || create_person
      People::AccountInviter.new(person: person).call if person
      true
    end

    private

    def normalized_email
      email.to_s.strip.downcase
    end

    def create_person
      result = People::PersonCreator.new(
        first_name: first_name.strip, last_name: last_name.strip, email: normalized_email,
        newsletter_subscribed: newsletter_subscribed, newsletter_source: "web"
      ).call
      return result.person if result.success?

      Rails.logger.warn("[web.signup] person not created: #{result.message}")
      nil
    end
  end
end
