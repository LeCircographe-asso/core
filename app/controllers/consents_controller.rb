# frozen_string_literal: true

# Acceptation des CGU et de la politique de confidentialité par un compte qui ne l'a pas encore
# horodatée (comptes antérieurs à l'activation par lien, comptes créés par le staff).
class ConsentsController < ApplicationController
  skip_consent_check

  def edit
    redirect_to after_authentication_url unless Current.user.consent_required?
  end

  def update
    if Current.user.accept_terms_and_privacy(terms: params[:terms], privacy: params[:privacy])
      redirect_to after_authentication_url, notice: t(".success"), status: :see_other
    else
      flash.now[:alert] = Current.user.errors.full_messages.to_sentence
      render :edit, status: :unprocessable_content
    end
  end
end
