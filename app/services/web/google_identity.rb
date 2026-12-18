# frozen_string_literal: true

module Web
  # What the app keeps from Google's answer, between the callback and the confirmation page
  # (stored in the encrypted session cookie, 15 minutes at most). The uid is stable; the email is
  # the one Google has verified at sign-in time.
  GoogleIdentity = Data.define(:uid, :email, :first_name, :last_name, :issued_at) do
    def self.from_auth(auth)
      info = auth&.info
      return nil if info.nil?

      email = info.email.to_s.strip.downcase
      new(
        uid: auth.uid.to_s,
        # Google leaves the email out (and drops email_verified) when it has not checked the mailbox.
        email: info.email_verified == true ? email : "",
        first_name: info.first_name.to_s.strip,
        last_name: info.last_name.to_s.strip,
        issued_at: Time.current.to_i
      )
    end

    def self.from_session(hash)
      return nil unless hash.is_a?(Hash)

      identity = new(**hash.symbolize_keys.slice(*members))
      identity unless identity.expired?
    rescue ArgumentError
      nil
    end

    def complete?
      uid.present? && email.match?(Identity::EmailPolicy::FORMAT)
    end

    def expired?
      Time.zone.at(issued_at.to_i) < 15.minutes.ago
    end

    def to_session
      to_h.transform_keys(&:to_s)
    end
  end
end
