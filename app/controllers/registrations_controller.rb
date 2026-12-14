# frozen_string_literal: true

# Inscription publique : fiche + lien d'activation (docs/domain/happy_path_flows.md §2 et §9).
class RegistrationsController < ApplicationController
  allow_unauthenticated_access only: %i[new create]
  # Per IP. 30 so that a whole group signing up on one network (a class, the venue's Wi-Fi) is not refused.
  rate_limit to: 30, within: 1.hour, only: :create,
             with: -> { redirect_to new_registration_path, alert: I18n.t("registrations.rate_limited_alert") }

  before_action :ensure_public_registration_enabled!, only: %i[new create]
  before_action :redirect_signed_in_user, only: %i[new create]

  def new
    @signup = Web::Signup.new(email: session[:newsletter_email])
  end

  # Même réponse que l'email soit nouveau, déjà sur une fiche ou déjà doté d'un compte.
  def create
    @signup = Web::Signup.new(signup_params)

    if @signup.save
      redirect_to new_session_path, flash: { info: t(".check_your_inbox") }, status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  private

  def ensure_public_registration_enabled!
    return if FeatureFlag.enabled?(:public_registration)

    redirect_to root_path, alert: t("registrations.disabled_notice"), status: :see_other
  end

  def redirect_signed_in_user
    redirect_to root_path if authenticated?
  end

  def signup_params
    params.expect(signup: %i[first_name last_name email newsletter_subscribed])
  end
end
