# frozen_string_literal: true

module Admin
  # Écran d'accueil : recherche, panier, encaissement et pointage en un passage
  # (docs/domain/happy_path_flows.md §8).
  class FrontDesksController < BaseController
    require_permission "sales.record"

    def show
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t(".title"), nil
    end
  end
end
