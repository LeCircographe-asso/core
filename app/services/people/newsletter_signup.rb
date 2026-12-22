# frozen_string_literal: true

module People
  # Inscription à la newsletter depuis le site. Une adresse valide reçoit toujours la même réponse : on ne dit
  # pas qui est déjà inscrit. Personne n'est inscrit ici : l'adresse est gardée en attente (subscribed: false)
  # et reçoit un email, que seule la personne qui la lit peut confirmer (People::NewsletterConfirmation).
  # Une adresse déjà inscrite ne reçoit rien.
  class NewsletterSignup < BaseService
    attribute :email, :string
    attribute :source, :string, default: "web"

    validates :email, presence: true, format: { with: Identity::EmailPolicy::FORMAT }

    def email=(value)
      super(value.to_s.strip.downcase.presence)
    end

    def call
      return failure(I18n.t("users.newsletter_signup.email_blank_alert")) unless valid?

      subscriber = NewsletterSubscriber.find_by(email:) || waiting_subscriber
      NewsletterMailer.confirm(subscriber).deliver_later unless subscriber.subscribed?

      success(message: I18n.t("users.newsletter_signup.success"))
    end

    private

    def waiting_subscriber
      NewsletterSubscriber.create!(email:, subscribed: false, source:, person: Person.find_by(email:))
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      NewsletterSubscriber.find_by(email:) || raise # sent twice: the first one did the job
    end
  end
end
