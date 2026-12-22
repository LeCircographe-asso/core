# frozen_string_literal: true

module Exports
  # "Newsletter": one row per subscribed address, with its own unsubscribe link for the mailing tool.
  class NewsletterSubscribers < Base
    export_version 1

    column(:first_name) { |subscriber| subscriber.person&.first_name }
    column(:last_name) { |subscriber| subscriber.person&.last_name }
    column(:email, &:email)
    column(:unsubscribe_url) { |subscriber| @unsubscribe_url.call(subscriber.unsubscribe_token) if subscriber.unsubscribe_token }

    # unsubscribe_url: gives the link for a token (the controller knows the host).
    def initialize(unsubscribe_url:, **)
      super(**)
      @unsubscribe_url = unsubscribe_url
    end

    private

    def scope
      NewsletterSubscriber.subscribed.includes(:person)
    end
  end
end
