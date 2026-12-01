# frozen_string_literal: true

# « Masquer » sur la bannière d'accueil de l'espace membre.
class WelcomeBannersController < ApplicationController
  def destroy
    Current.user.update!(welcome_dismissed_at: Time.current)
    redirect_to user_path(Current.user), status: :see_other
  end
end
