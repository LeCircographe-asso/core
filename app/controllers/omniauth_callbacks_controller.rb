# frozen_string_literal: true

# Google's answer to « Continuer avec Google » (docs/domain/happy_path_flows.md §10).
class OmniauthCallbacksController < ApplicationController
  include GoogleSignInGate

  allow_unauthenticated_access
  skip_consent_check
  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to new_session_path, alert: I18n.t("sessions.rate_limited_alert") }

  def create
    return link_to_signed_in_account if authenticated?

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
    back = authenticated? ? settings_path : new_session_path
    redirect_to back, alert: t("google_sign_in.failure_alert"), status: :see_other
  end

  private

  # « Associer mon compte Google » from the settings: the Google email may differ from the login email.
  def link_to_signed_in_account
    identity = Web::GoogleIdentity.from_auth(request.env["omniauth.auth"])
    result = Web::GoogleLink.new(user: Current.user, identity: identity).call
    flash_message = result.success? ? { notice: t("google_links.linked") } : { alert: t("google_links.refusals.#{result.refusal}") }
    redirect_to settings_path, status: :see_other, **flash_message
  end
end
