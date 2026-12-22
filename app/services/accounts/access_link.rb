# frozen_string_literal: true

module Accounts
  # "Send me a link", one rule for every page that offers it (forgotten password, activate my space).
  # Whoever types an address gets the link that fits what the site knows of it, and the page answers
  # the same thing to everyone:
  # - an account in use: the link to choose a new password;
  # - a closed account: the email that says so;
  # - a record without an account: the activation link;
  # - an unknown address: nothing.
  class AccessLink
    def self.send_to(email)
      email = email.to_s.strip.downcase
      return if email.blank?

      if (user = User.find_by(email_address: email))
        (user.deleted? ? PasswordsMailer.account_closed(user) : PasswordsMailer.reset(user)).deliver_later
      elsif (person = Person.active.find_by(email: email))
        People::AccountInviter.new(person: person).call
      end
    end
  end
end
