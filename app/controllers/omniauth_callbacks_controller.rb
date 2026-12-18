# frozen_string_literal: true

# Google's answer to « Continuer avec Google » (docs/domain/happy_path_flows.md §10).
class OmniauthCallbacksController < ApplicationController
  include GoogleSignInGate

  allow_unauthenticated_access
  skip_consent_check
  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to new_session_path, alert: I18n.t("sessions.rate_limited_alert") }

  def create
    return redirect_to(root_path, status: :see_other, notice: t("sessions.already_signed_in_notice")) if authenticated?

    result = Web::GoogleSignIn.new(auth: request.env["omniauth.auth"]).call

    if result.signed_in?
      start_new_session_for(result.user)
      redirect_to after_authentication_url, notice: t("sessions.create.login_success_notice"), status: :see_other
    elsif result.needs_confirmation?
      session[:google_identity] = result.identity.to_session
      redirect_to new_google_account_path, status: :see_other
    else
      redirect_to new_session_path, alert: t("google_sign_in.refusals.#{result.refusal}"), status: :see_other
    end
  end

  # Cancelled on Google's page, or the handshake failed (config/initializers/omniauth.rb, on_failure).
  def failure
    redirect_to new_session_path, alert: t("google_sign_in.failure_alert"), status: :see_other
  end
end
