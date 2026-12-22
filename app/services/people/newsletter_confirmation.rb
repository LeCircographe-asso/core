# frozen_string_literal: true

module People
  # The link of the confirmation email (People::NewsletterSignup): nobody is subscribed before the
  # reader of the address says so. The link is the subscriber's own token: valid 7 days, void after
  # any other choice (confirmed once, or unsubscribed since).
  class NewsletterConfirmation
    def initialize(token)
      @token = token.to_s
    end

    # The address the link confirms, nil when the link is wrong, too old or already used.
    def email = subscriber&.email

    def call
      return false unless subscriber

      subscriber.resubscribe!
      ActiveSupport::Notifications.instrument("people.newsletter_signed_up", email: subscriber.email, person_id: subscriber.person_id,
                                                                             subscriber_id: subscriber.id, source: subscriber.source)
      true
    end

    private

    def subscriber
      @subscriber ||= NewsletterSubscriber.find_by_token_for(:resubscription, @token)
    end
  end
end
