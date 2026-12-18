# frozen_string_literal: true

# « Continuer avec Google » stays closed until a super admin turns on the google_sign_in switch.
module GoogleSignInGate
  extend ActiveSupport::Concern

  included do
    before_action :ensure_google_sign_in_enabled!
  end

  private

  def ensure_google_sign_in_enabled!
    return if FeatureFlag.enabled?(:google_sign_in)

    redirect_to new_session_path, alert: t("google_sign_in.disabled"), status: :see_other
  end
end
