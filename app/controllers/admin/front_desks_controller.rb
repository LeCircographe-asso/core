# frozen_string_literal: true

module Admin
  # Écran d'accueil : recherche, panier, encaissement et pointage en un passage
  # (docs/domain/happy_path_flows.md §8).
  class FrontDesksController < BaseController
    include FrontDeskVisit

    require_permission "sales.record"

    def show
      @group_offers = visit.group_offers.ordered
      @initial_person = Person.active.find_by(id: params[:person_id]) if params[:person_id].present?
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      if visit.event
        add_breadcrumb I18n.t("breadcrumbs.admin.events.events"), admin_events_path
        add_breadcrumb visit.event.name, nil
      else
        @events_today = Event.on_day(Date.current).by_date
        add_breadcrumb t(".title"), nil
      end
    end
  end
end
