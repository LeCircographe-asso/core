# frozen_string_literal: true

# Bannière d'accueil de l'espace membre : elle disparaît avec « Masquer », ou quand on suit son lien
# « Adhérer », qui mène alors à la page Adhérer.
class WelcomeBannersController < ApplicationController
  def destroy
    Current.user.update!(welcome_dismissed_at: Time.current)
    redirect_to params[:step] == "membership" ? adhesion_path : user_path, status: :see_other
  end
end
