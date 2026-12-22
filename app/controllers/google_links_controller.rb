# frozen_string_literal: true

# Google on a signed-in account (docs/domain/happy_path_flows.md §10). Linking from the settings goes
# through Google (OmniauthCallbacksController); this controller answers the offer shown after a
# password sign-in that came from « J'ai déjà un espace avec une autre adresse », and removes Google.
class GoogleLinksController < ApplicationController
  include GoogleSignInGate

  skip_before_action :ensure_google_sign_in_enabled!, only: :destroy # removing stays possible when the switch is off
  before_action :set_offer, only: %i[offer accept]

  def offer; end

  def accept
    session.delete(:google_link_offer)
    result = Web::GoogleLink.new(user: Current.user, identity: @identity).call
    flash_message = result.success? ? { notice: t("google_links.linked") } : { alert: t("google_links.refusals.#{result.refusal}") }
    redirect_to after_authentication_url, status: :see_other, **flash_message
  end

  def decline
    session.delete(:google_link_offer)
    redirect_to after_authentication_url, status: :see_other
  end

  # The password stays valid; an account made through Google gets one with « Mot de passe oublié ».
  def destroy
    Current.user.update!(provider: nil, uid: nil)
    ActiveSupport::Notifications.instrument("account.google_unlinked", user_id: Current.user.id)
    redirect_to settings_path, notice: t("google_links.unlinked"), status: :see_other
  end

  private

  def set_offer
    @identity = Web::GoogleIdentity.from_session(session[:google_link_offer])
    return if @identity&.complete?

    session.delete(:google_link_offer)
    redirect_to after_authentication_url, status: :see_other
  end
end
