# frozen_string_literal: true

class PasswordsController < ApplicationController
  allow_unauthenticated_access
  skip_consent_check
  rate_limit to: 5, within: 15.minutes, only: :create, name: "request",
              with: -> { redirect_to new_password_path, alert: I18n.t("passwords.rate_limited_alert") }
  rate_limit to: 10, within: 1.hour, only: :update, name: "change",
              with: -> { redirect_to new_password_path, alert: I18n.t("passwords.reset_rate_limited_alert") }
  # From the settings, signed in: a POST, so that no link or image elsewhere can trigger it, and a few per quarter hour.
  rate_limit to: 3, within: 15.minutes, only: :request_reset, name: "request_from_settings",
              with: -> { redirect_to user_path, alert: I18n.t("passwords.rate_limited_alert") }
  before_action :set_user_by_token, only: %i[edit update]

  def new; end

  def edit; end

  def create
    email = params[:email_address].to_s.strip.downcase
    if (user = User.find_by(email_address: email))
      # The page gives the same answer to everyone: only the email says that the account is closed.
      (user.deleted? ? PasswordsMailer.account_closed(user) : PasswordsMailer.reset(user)).deliver_later
    elsif (person = Person.active.find_by(email: email))
      # No account yet: the activation link, which sets a first password.
      People::AccountInviter.new(person: person).call
    end

    redirect_to new_session_path, flash: { info: t(".reset_instructions_sent_generic") }
  end

  def update
    # Rails ignores an empty password: without this, the page would announce a change that never happened.
    if params[:password].blank?
      @user.errors.add(:password, :blank)
      return render :edit, status: :unprocessable_content
    end

    if @user.update(params.permit(:password, :password_confirmation))
      PasswordsMailer.changed(@user).deliver_later
      @user.sessions.destroy_all
      redirect_to new_session_path, notice: t(".password_reset_success")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def request_reset
    if authenticated?
      PasswordsMailer.reset(current_user).deliver_later
      redirect_to user_path, notice: t(".sent_to_email_notice", email: current_user.email_address)
    else
      redirect_to new_session_path, alert: t(".must_be_signed_in_alert")
    end
  end

  private

  def set_user_by_token
    @user = User.find_by_token_for(:password_reset, params[:token]) || User.find_by_token_for(:account_setup, params[:token])
    redirect_to new_password_path, alert: I18n.t("passwords.invalid_token_alert") unless @user
  end
end
