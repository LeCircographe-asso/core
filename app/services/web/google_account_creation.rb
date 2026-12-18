# frozen_string_literal: true

module Web
  # Confirmation page of "Continuer avec Google" (docs/domain/happy_path_flows.md §10): creates the
  # web account once the person has accepted the terms and the privacy policy, like the activation
  # link does (§9). On the record that has the Google email if there is one, otherwise on a new record
  # (only while public sign-up is open). Everything is checked again: the page may have stayed open.
  class GoogleAccountCreation
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :user, :message, keyword_init: true)
    CreationError = Class.new(StandardError)

    attr_accessor :identity

    attribute :terms, :string
    attribute :privacy, :string

    def call
      return failure(I18n.t("google_sign_in.refusals.expired")) unless identity&.complete?

      user = ActiveRecord::Base.transaction do
        person = Person.lock.find_by(email: identity.email)
        if person
          return failure(I18n.t("google_sign_in.refusals.unavailable")) unless person.can_activate_account?
        else
          return failure(I18n.t("google_sign_in.refusals.registration_closed")) unless FeatureFlag.enabled?(:public_registration)

          person = create_person
        end
        build_user(person).tap(&:save!)
      end

      ActiveSupport::Notifications.instrument("account.activated", person_id: user.person_id, user_id: user.id, via: "google")
      Result.new(success?: true, user: user, message: I18n.t("google_sign_in.created"))
    rescue ActiveRecord::RecordInvalid => e
      failure(e.record.errors.full_messages.to_sentence)
    rescue ActiveRecord::RecordNotUnique, CreationError
      failure(I18n.t("google_sign_in.refusals.unavailable"))
    end

    private

    def create_person
      result = People::PersonCreator.new(
        first_name: identity.first_name.presence || "Web", last_name: identity.last_name.presence || "User",
        email: identity.email, newsletter_subscribed: false, newsletter_source: "web"
      ).call
      return result.person if result.success?

      Rails.logger.warn("[web.google_account_creation] person not created: #{result.message}")
      raise CreationError, result.message
    end

    # Same account as the activation link: no role, the record's email, consent dated now. The password
    # is random and never shown: "Mot de passe oublié" sets one if the person wants it later.
    def build_user(person)
      now = Time.current
      password = SecureRandom.base58(40)
      person.build_user(
        email_address: person.email, password: password, password_confirmation: password, system_role: "no_role",
        provider: GoogleSignIn::PROVIDER, uid: identity.uid,
        cgu: terms.to_s, privacy_policy: privacy.to_s, # nil would skip the acceptance check
        terms_accepted_at: now, privacy_accepted_at: now
      )
    end

    def failure(message)
      Result.new(success?: false, user: nil, message: message)
    end
  end
end
