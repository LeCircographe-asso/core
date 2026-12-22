# frozen_string_literal: true

module People
  # Inscription à la newsletter depuis le site. Une adresse valide reçoit toujours la même réponse : on ne dit
  # pas qui est déjà inscrit. Personne n'est inscrit ici : l'adresse reçoit un email, et seule la personne
  # qui la lit confirme (People::NewsletterConfirmation). Une adresse déjà inscrite ne reçoit rien.
  class NewsletterSignup < BaseService
    attribute :email, :string
    attribute :source, :string, default: "web"

    validates :email, presence: true, format: { with: Identity::EmailPolicy::FORMAT }

    def email=(value)
      super(value.to_s.strip.downcase.presence)
    end

    def call
      return failure(I18n.t("users.newsletter_signup.email_blank_alert")) unless valid?

      NewsletterMailer.confirm(email).deliver_later unless NewsletterSubscriber.subscribed.exists?(email:)

      success(message: I18n.t("users.newsletter_signup.success"))
    end
  end
end
