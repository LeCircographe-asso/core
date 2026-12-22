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
    validates :email, presence: true, format: { with: Identity::EmailPolicy::FORMAT }

    def email=(value)
      super(value.to_s.strip.downcase.presence)
    end

    def save
      return false unless valid?

      # Already an account on this address (in use or closed): the same email as "forgotten password",
      # so that nobody waits for a link that will not come (Accounts::AccessLink).
      if User.exists?(email_address: email)
        Accounts::AccessLink.send_to(email)
        return true
      end

      person = Person.active.find_by(email: email) || create_person
      # The address is not proven yet: the newsletter wish travels in the activation link, and the
      # activation form, reached from that address only, is where it is confirmed.
      People::AccountInviter.new(person: person, newsletter: newsletter_subscribed).call if person
      true
    end

    private

    def create_person
      result = People::PersonCreator.new(
        first_name: first_name.strip, last_name: last_name.strip, email: email
      ).call
      return result.person if result.success?

      Rails.logger.warn("[web.signup] person not created: #{result.message}")
      nil
    end
  end
end
