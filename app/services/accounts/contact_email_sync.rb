# frozen_string_literal: true

module Accounts
  # The login address changed: the contact address and the newsletter follow, but only when they
  # were the same one. Run inside the transaction that changes the login.
  class ContactEmailSync
    def self.call(user:, previous_email:)
      person = user.person
      return unless person && person.email == previous_email

      # Columns only: an older, imperfect record must not block the change of address.
      person.update_columns(email: user.email_address, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      move_newsletter(person, previous_email, user.email_address)
    end

    def self.move_newsletter(person, previous_email, new_email)
      subscriber = NewsletterSubscriber.find_by(email: previous_email, person: [ person, nil ])
      return unless subscriber

      existing = NewsletterSubscriber.find_by(email: new_email)
      return subscriber.update!(email: new_email, person: person) unless existing

      # The new address is already on the list, with its own choice: keep that one.
      subscriber.destroy!
      existing.update!(person: person)
    end
    private_class_method :move_newsletter
  end
end
