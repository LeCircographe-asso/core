# frozen_string_literal: true

# « Activer mon espace » : une fiche (créée au comptoir, importée ou inscrite sur le site) obtient son
# compte web par un lien signé envoyé à SON email (docs/domain/happy_path_flows.md §9).
class AccountActivationsController < ApplicationController
  allow_unauthenticated_access
  skip_consent_check
  rate_limit to: 5, within: 15.minutes, only: :create, name: "request",
             with: -> { redirect_to new_account_activation_path, alert: I18n.t("account_activations.rate_limited_alert") }
  rate_limit to: 10, within: 1.hour, only: :update, name: "change",
             with: -> { redirect_to new_account_activation_path, alert: I18n.t("account_activations.rate_limited_alert") }

  before_action :redirect_signed_in_user, only: %i[new create]
  before_action :set_person_by_token, only: %i[edit update]

  def new; end

  # Réponse identique que la fiche existe ou non : on ne révèle pas qui est adhérent.
  def create
    email = params[:email_address].to_s.strip.downcase
    if (user = User.find_by(email_address: email))&.deleted?
      PasswordsMailer.account_closed(user).deliver_later
    elsif (person = Person.active.find_by(email: email))
      People::AccountInviter.new(person: person).call
    end

    redirect_to new_session_path, flash: { info: t(".sent_generic") }
  end

  def edit; end

  def update
    result = People::AccountActivator.new(person: @person, **activation_params).call

    if result.success?
      start_new_session_for(result.user)
      redirect_to user_path(result.user), notice: result.message, status: :see_other
    else
      @error = result.message
      render :edit, status: :unprocessable_content
    end
  end

  private

  def redirect_signed_in_user
    redirect_to root_path if authenticated?
  end

  def set_person_by_token
    @person = Person.active.find_by_token_for(:account_activation, params[:token])
    redirect_to new_account_activation_path, alert: t("account_activations.invalid_token_alert") unless @person&.can_activate_account?
  end

  def activation_params
    params.permit(:password, :password_confirmation, :terms, :privacy).to_h.symbolize_keys
  end
end
