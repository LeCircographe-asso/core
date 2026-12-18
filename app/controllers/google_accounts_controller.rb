# frozen_string_literal: true

# Confirmation page of « Continuer avec Google » (docs/domain/happy_path_flows.md §10): Google has
# answered with an email that has no web account yet. The account is created only here, with the
# consent, on the record that has this email or on a new record.
class GoogleAccountsController < ApplicationController
  include GoogleSignInGate

  allow_unauthenticated_access
  skip_consent_check
  rate_limit to: 10, within: 1.hour, only: :create,
             with: -> { redirect_to new_session_path, alert: I18n.t("sessions.rate_limited_alert") }

  before_action :redirect_signed_in_user, only: %i[new create]
  before_action :set_identity, only: %i[new create]

  def new; end

  def create
    result = Web::GoogleAccountCreation.new(identity: @identity, terms: params[:terms], privacy: params[:privacy]).call

    if result.success?
      session.delete(:google_identity)
      start_new_session_for(result.user)
      redirect_to user_path(result.user), notice: result.message, status: :see_other
    else
      @error = result.message
      render :new, status: :unprocessable_content
    end
  end

  # « J'ai déjà un espace avec une autre adresse » : after the password sign-in, the person is offered
  # to link this Google identity to that account (GoogleLinksController#offer).
  def destroy
    session[:google_link_offer] = session.delete(:google_identity)
    redirect_to new_session_path, status: :see_other
  end

  private

  def redirect_signed_in_user
    redirect_to root_path if authenticated?
  end

  def set_identity
    @identity = Web::GoogleIdentity.from_session(session[:google_identity])
    return redirect_to(new_session_path, alert: t("google_sign_in.refusals.expired"), status: :see_other) unless @identity&.complete?

    @person = Person.active.find_by(email: @identity.email)
  end
end
