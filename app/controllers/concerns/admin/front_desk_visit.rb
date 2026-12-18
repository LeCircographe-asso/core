# frozen_string_literal: true

module Admin
  # Contexte d'un passage au comptoir, lu dans l'adresse : /admin/front_desk (accueil habituel) ou
  # /admin/events/:event_id/front_desk (accueil d'un événement).
  module FrontDeskVisit
    extend ActiveSupport::Concern

    included do
      before_action :require_open_event
      helper_method :visit, :visit_path
    end

    private

    def visit
      @visit ||= params[:event_id].present? ? ::FrontDesk::EventVisit.new(Event.find_by_param!(params.expect(:event_id))) : ::FrontDesk::TrainingVisit.new
    end

    # visit_path(:front_desk), visit_path(:front_desk, :people) : même contexte que la page en cours.
    def visit_path(*, **)
      polymorphic_path([ :admin, visit.event, * ].compact, **)
    end

    def require_open_event
      return if visit.event.nil? || visit.event.front_desk_open?

      redirect_to admin_events_path, alert: t("admin.front_desks.event_closed", name: visit.event.name), status: :see_other
    end
  end
end
