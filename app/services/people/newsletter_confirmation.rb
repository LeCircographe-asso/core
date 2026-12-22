# frozen_string_literal: true

module People
  # The link of the confirmation email (People::NewsletterSignup). Nobody is subscribed before the
  # reader of the address says so: a new address is not even stored until then.
  #
  # Two kinds of token, both valid 7 days:
  # - an address that had unsubscribed: NewsletterSubscriber's own token, void after any other choice;
  # - a new address: the address itself, signed. It only ever creates the subscriber.
  class NewsletterConfirmation
    EXPIRES_IN = 7.days
    PURPOSE = :newsletter_confirmation

    def self.token_for(email)
      subscriber = NewsletterSubscriber.find_by(email:)
      return subscriber.generate_token_for(:resubscription) if subscriber

      Rails.application.message_verifier(PURPOSE).generate(email, expires_in: EXPIRES_IN, purpose: PURPOSE)
    end

    def initialize(token, source: "web")
      @token = token.to_s
      @source = source
    end

    # The address the link confirms, nil when the link is wrong, too old or already overtaken.
    def email
      returning_subscriber&.email || new_email
    end

    def call
      return returning_subscriber.resubscribe! if returning_subscriber
      return false unless new_email

      subscribe_new_address
      true
    end

    private

    attr_reader :token, :source

    def returning_subscriber
      @returning_subscriber ||= NewsletterSubscriber.find_by_token_for(:resubscription, token)
    end

    # Usable while no choice was made since: the address is still unknown, or already subscribed by this link.
    def new_email
      return @new_email if defined?(@new_email)

      signed = Rails.application.message_verifier(PURPOSE).verified(token, purpose: PURPOSE)
      existing = signed && NewsletterSubscriber.find_by(email: signed)
      @new_email = signed if signed && (existing.nil? || existing.subscribed?)
    end

    def subscribe_new_address
      return if NewsletterSubscriber.exists?(email: new_email)

      subscriber = NewsletterSubscriber.create!(email: new_email, subscribed: true, source:, person: Person.find_by(email: new_email))
      ActiveSupport::Notifications.instrument("people.newsletter_signed_up", email: new_email, person_id: subscriber.person_id,
                                                                             subscriber_id: subscriber.id, source:)
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      raise unless NewsletterSubscriber.exists?(email: new_email) # confirmed twice: the first one did the job
    end
  end
end
