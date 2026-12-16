# frozen_string_literal: true

module People
  # Inscription à la newsletter depuis le site. Une adresse valide reçoit toujours la même réponse : on ne dit
  # pas qui est déjà inscrit. Une adresse désinscrite doit confirmer par email, n'importe qui peut la saisir.
  class NewsletterSignup < BaseService
    attribute :email, :string
    attribute :source, :string, default: "web"

    validates :email, presence: true, format: { with: Identity::EmailPolicy::FORMAT }

    def email=(value)
      super(value.to_s.strip.downcase.presence)
    end

    def call
      return failure(I18n.t("users.newsletter_signup.email_blank_alert")) unless valid?

      existing = NewsletterSubscriber.find_by(email:)
      if existing.nil?
        subscribe
      elsif !existing.subscribed?
        NewsletterMailer.confirm(existing).deliver_later
      end

      success(message: I18n.t("users.newsletter_signup.success"))
    end

    private

    def subscribe
      subscriber = NewsletterSubscriber.create!(email:, subscribed: true, source:, person: Person.find_by(email:))
      ActiveSupport::Notifications.instrument("people.newsletter_signed_up", email:, person_id: subscriber.person_id,
                                                                             subscriber_id: subscriber.id, source:)
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      raise unless NewsletterSubscriber.exists?(email:) # sent twice: the first one did the job
    end
  end
end
