# frozen_string_literal: true

module People
  # Crée le compte web d'une fiche à partir du lien d'activation (docs/domain/happy_path_flows.md §9).
  # Le compte reprend l'email de la fiche : seule la personne qui lit cette boîte peut l'activer.
  # Le consentement (CGU, politique de confidentialité) est obligatoire et horodaté.
  class AccountActivator
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :user, :errors, :message, keyword_init: true)

    attr_accessor :person

    attribute :password, :string
    attribute :password_confirmation, :string
    attribute :terms, :string
    attribute :privacy, :string
    attribute :newsletter, :boolean, default: false

    def call
      person.with_lock do
        return failure(I18n.t("account_activations.errors.unavailable")) unless person.can_activate_account?

        now = Time.current
        user = person.build_user(
          email_address: person.email, password: password, password_confirmation: password_confirmation,
          system_role: "no_role", cgu: terms.to_s, privacy_policy: privacy.to_s, # nil would skip the acceptance check
          terms_accepted_at: now, privacy_accepted_at: now
        )
        return failure(user.errors.full_messages.to_sentence, user.errors.full_messages) unless user.save

        subscribe_to_newsletter! if newsletter
        ActiveSupport::Notifications.instrument("account.activated", person_id: person.id, user_id: user.id)
        Result.new(success?: true, user: user, errors: [], message: I18n.t("account_activations.update.success"))
      end
    end

    private

    # Ticked on the activation form: the address is proven by the link, no second email is needed.
    def subscribe_to_newsletter!
      subscriber = NewsletterSubscriber.find_or_initialize_by(email: person.email)
      subscriber.source ||= "web"
      subscriber.update!(person: person, subscribed: true, unsubscribed_at: nil)
    end

    def failure(message, errors = nil)
      Result.new(success?: false, user: nil, errors: Array(errors || message), message: message)
    end
  end
end
