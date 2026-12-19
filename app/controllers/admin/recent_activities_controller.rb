# frozen_string_literal: true

module Admin
  # Le panneau « Activité récente » seul, rechargé par les tableaux de bord ouverts (BroadcastsRecentActivity).
  class RecentActivitiesController < BaseController
    def show
      # Adresse ouverte hors du panneau, par exemple au retour d'une connexion expirée.
      return redirect_to admin_dashboard_index_path unless turbo_frame_request?

      @recent_activity = Admin::RecentActivity.new(user: Current.user).call
    end

    private

    # Ce sont les actions des autres qui rechargent le panneau : la personne devant l'écran n'a rien fait.
    def counts_as_activity? = false
  end
end
