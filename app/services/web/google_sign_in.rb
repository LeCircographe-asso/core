# frozen_string_literal: true

module Web
  # "Continuer avec Google" (docs/domain/happy_path_flows.md §10): decides what the Google answer
  # leads to. Google has checked the mailbox (email_verified), so the address proves as much as a
  # click on the activation link (§9). Nothing is created here: a new web account is made only
  # after the confirmation page, with the consent given there (Web::GoogleAccountCreation).
  #
  #   1. Account already linked to this Google identity   → signed in (refused if the account is closed)
  #   2. Account whose login email is the Google email     → Google is linked, an email says so, signed in
  #   3. Record (Person) with this email and no account   → confirmation page, then account on that record
  #   4. Unknown email, public sign-up open               → confirmation page, then new record + account
  #   Refused: email not verified by Google, closed account, archived record, record whose account
  #   signs in with another address, account already linked to another Google identity, sign-up closed.
  class GoogleSignIn
    PROVIDER = "google_oauth2"

    Result = Struct.new(:outcome, :user, :identity, :person, :refusal, keyword_init: true) do
      def signed_in? = outcome == :signed_in
      def needs_confirmation? = outcome == :confirm
    end

    def initialize(auth:)
      @identity = GoogleIdentity.from_auth(auth)
    end

    def call
      return refused(:unverified_email) unless identity&.complete?

      linked = User.find_by(provider: PROVIDER, uid: identity.uid)
      return sign_in(linked) if linked

      user = User.find_by(email_address: identity.email)
      return link_and_sign_in(user) if user

      person = Person.find_by(email: identity.email)
      return refused(:archived_record) if person&.archived?
      return refused(:other_login_email) if person&.user
      return Result.new(outcome: :confirm, identity: identity, person: person) if person
      return refused(:registration_closed) unless FeatureFlag.enabled?(:public_registration)

      Result.new(outcome: :confirm, identity: identity)
    end

    private

    attr_reader :identity

    def sign_in(user)
      return refused(:account_closed) if user.deleted?

      Result.new(outcome: :signed_in, user: user)
    end

    def link_and_sign_in(user)
      return refused(:account_closed) if user.deleted?
      return refused(:other_google_account) if user.uid.present?

      user.update!(provider: PROVIDER, uid: identity.uid)
      UserMailer.google_linked(user, identity.email).deliver_later
      ActiveSupport::Notifications.instrument("account.google_linked", user_id: user.id)
      Result.new(outcome: :signed_in, user: user)
    end

    def refused(reason)
      Rails.logger.info("[web.google_sign_in] refused reason=#{reason}")
      Result.new(outcome: :refused, refusal: reason)
    end
  end
end
