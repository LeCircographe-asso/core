# frozen_string_literal: true

# « Continuer avec Google » without the network: OmniAuth answers the callback with mock_auth.
OmniAuth.config.test_mode = true

module GoogleAuthHelpers
  def mock_google_auth(email:, uid: "google-uid-1", first_name: "Léa", last_name: "Martin", email_verified: true)
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid: uid,
      info: { email: email, email_verified: email_verified, first_name: first_name, last_name: last_name }
    )
  end

  # Cancelled on Google's page, or the handshake failed.
  def mock_google_failure(reason = :access_denied)
    OmniAuth.config.mock_auth[:google_oauth2] = reason
  end
end

RSpec.configure do |config|
  config.include GoogleAuthHelpers, type: :request
  config.after { OmniAuth.config.mock_auth[:google_oauth2] = nil }
end
