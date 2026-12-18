# frozen_string_literal: true

class EventsController < ApplicationController
  skip_before_action :require_authentication, only: %i[index show upcoming past]

  def index
    redirect_to page_path("news", anchor: "evenements")
  end

  def show
    @event = Event.find_by_param!(params.expect(:id))
    raise ActiveRecord::RecordNotFound if @event.draft? && !current_user&.can_access_admin_zone?
    return redirect_to(event_path(@event), status: :moved_permanently) if @event.readable_param_differs?(params[:id])

    @album = @event.gallery_albums.published.ordered.first
  end

  def upcoming
    @events = Event.published.upcoming.by_date.limit(6)
    frame_id = request.headers["Turbo-Frame"].presence

    respond_to do |format|
      format.html do
        if turbo_frame_request?
          partial_path, partial_locals =
            case frame_id
            when "activities-upcoming"
              [ "pages/news/events_grid", { events: @events } ]
            else
              [ "home/upcoming_events", { events: @events } ]
            end

          render partial: "shared/turbo_frame_wrapper",
                 locals: {
                   frame_id: frame_id || "events_upcoming",
                   partial_path: partial_path,
                   partial_locals: partial_locals
                 }
        else
          render :upcoming
        end
      end
    end
  end

  def past
    @events = Event.published.past.order(date: :desc).limit(9)
    frame_id = request.headers["Turbo-Frame"].presence
    respond_to do |format|
      format.html do
        if turbo_frame_request?
          render partial: "shared/turbo_frame_wrapper",
                 locals: {
                   frame_id: frame_id || "events_past",
                   partial_path: "pages/news/events_grid",
                   partial_locals: { events: @events }
                 }
        else
          render partial: "pages/news/events_grid", locals: { events: @events }
        end
      end
    end
  end
end
