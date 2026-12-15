# frozen_string_literal: true

class SettingsController < ApplicationController
  include ProfileSectionTurboStreams
  include NewsletterParamParser

  before_action :require_authentication

  # A 6-digit code must not be guessable: 5 tries per account, new codes included.
  rate_limit to: 5, within: User::EMAIL_CHANGE_CODE_TTL, only: :update, by: -> { Current.user.id },
             if: -> { params[:email_change] == "confirm" }, with: -> { too_many_email_change_attempts }
  # The address is free text: nobody should flood a stranger's inbox with codes.
  rate_limit to: 10, within: User::EMAIL_CHANGE_CODE_TTL, only: :update, by: -> { Current.user.id }, name: "email-codes",
             if: -> { params[:email_change] == "request" }, with: -> { too_many_email_change_attempts }

  def show
    @user = current_user
  end

  def update
    @user = current_user
    profile_context = params[:ui_context] == "profile"

    return handle_email_change(profile_context) if params.key?(:email_change)

    person_params = user_params
    newsletter_subscribed_value = extract_newsletter_subscribed!(source_params: person_params, person_params:)

    updater = Accounts::Updater.new(
      user_id: @user.id,
      person_attributes: person_params,
      newsletter_subscribed: newsletter_subscribed_value,
      updated_by_id: @user.id
    )

    result = updater.call

    return render_profile_section_success(t(".saved_notice"), profile_context) if result.success?

    render_profile_section_error(result.message, profile_context)
  end

  private

  def user_params
    params.expect(
      user: %i[image_rights newsletter_subscribed get_involved dyslexic_font]
    )
  end

  def too_many_email_change_attempts
    @user = current_user
    step = @user.email_change_pending? ? :code : :address
    render_email_change_step(step, error: t("settings.update.email_change_error_too_many"), email: requested_email.presence)
  end

  # Two steps in the same modal: the new address, then the code sent to it.
  def handle_email_change(profile_context)
    case params[:email_change]
    when "confirm" then confirm_email_change!(profile_context)
    when "restart"
      @user.clear_email_change_request!
      render_email_change_step(:address)
    else request_email_change_code!
    end
  end

  def requested_email
    params.dig(:user, :email_address).to_s.strip.downcase
  end

  def request_email_change_code!
    error = email_change_address_error(requested_email)
    return render_email_change_step(:address, error:, email: requested_email) if error

    code = format("%06d", SecureRandom.random_number(1_000_000))
    @user.store_email_change_request!(new_email: requested_email, code:)
    UserMailer.email_change_verification(@user, requested_email, code).deliver_now

    render_email_change_step(:code, notice: t("settings.update.email_change_code_sent_notice", email: requested_email))
  rescue StandardError => e
    Rails.logger.error("[SettingsController] email change code request failed: #{e.message}")
    # No code left: the next visit must not ask for one.
    @user.reload.clear_email_change_request! if @user.pending_email_address_in_database
    render_email_change_step(:address, error: t("settings.update.email_change_error_send_failed"), email: requested_email)
  end

  def email_change_address_error(new_email)
    return t("settings.update.email_change_error_blank") if new_email.blank?
    return t("settings.update.email_change_error_invalid") unless new_email.match?(Identity::EmailPolicy::FORMAT)
    return t("settings.update.email_change_error_unchanged") if new_email == @user.email_address

    t("settings.update.email_change_error_taken") if User.where.not(id: @user.id).exists?(email_address: new_email)
  end

  def confirm_email_change!(profile_context)
    pending_email = @user.pending_email_address
    return render_email_change_step(:address, error: t("settings.update.email_change_error_no_request")) if pending_email.blank?
    return render_email_change_step(:address, error: t("settings.update.email_change_error_expired"), email: pending_email) if @user.email_change_code_expired?

    unless @user.email_change_code_valid?(params[:email_verification_code].to_s.strip)
      return render_email_change_step(:code, error: t("settings.update.email_change_error_invalid_code"))
    end

    previous_email = @user.email_address
    @user.transaction do
      @user.update!(email_address: pending_email)
      Accounts::ContactEmailSync.call(user: @user, previous_email:)
      @user.clear_email_change_request!
      # Signed in elsewhere with the old address: those devices sign in again, this one stays.
      @user.sessions.where.not(id: Current.session.id).destroy_all
    end
    UserMailer.login_email_changed(@user, previous_email, by_staff: false).deliver_later

    render_profile_section_success(t("settings.update.email_change_success_notice"), profile_context, reload_user: true)
  rescue ActiveRecord::RecordInvalid => e
    error = e.record.errors.full_messages.to_sentence
    @user.reload
    render_email_change_step(:address, error:, email: pending_email)
  end

  # Only the content of the modal changes: it stays open, with what was typed and the error inside.
  def render_email_change_step(step, error: nil, email: nil, notice: nil)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.update(
          ProfileSectionDomIds::EMAIL_CHANGE,
          partial: "settings/email_change_step",
          locals: { user: @user, embedded: params[:ui_context] == "profile", step:, error:, email: }
        ), status: error ? :unprocessable_content : :ok
      end
      format.html do
        next redirect_to(settings_path, notice:, status: :see_other) unless error

        flash.now[:alert] = error
        render :show, status: :unprocessable_content
      end
    end
  end

  def render_profile_section_success(message, profile_context, reload_user: false)
    account_user = reload_user ? @user.reload : @user

    respond_to do |format|
      format.turbo_stream do
        flash.now[:notice] = message
        render turbo_stream: profile_account_section_update_streams(
          account_user,
          embedded: profile_context,
          compact: profile_context
        )
      end
      format.html { redirect_to settings_path, notice: message, status: :see_other }
    end
  end

  def render_profile_section_error(message, profile_context)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:alert] = message
        render turbo_stream: profile_account_section_update_streams(
          @user,
          embedded: profile_context,
          compact: profile_context
        ), status: :unprocessable_content
      end
      format.html do
        flash.now[:alert] = message
        render :show, status: :unprocessable_content
      end
    end
  end
end
