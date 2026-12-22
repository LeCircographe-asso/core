# frozen_string_literal: true

module Admin
  class EventsController < BaseController
    include ActionView::RecordIdentifier

    require_permission "events.manage"
    before_action :set_breadcrumbs

    def index
      @events = Event.includes(:event_interests, attendance_list: :attendances)
      add_breadcrumb I18n.t("breadcrumbs.admin.events.events"), nil
    end

    def new
      @event = Event.new
      add_breadcrumb I18n.t("breadcrumbs.admin.events.events"), admin_events_path
      add_breadcrumb I18n.t("breadcrumbs.admin.events.new_event"), nil
    end

    def edit
      @event = Event.find_by_param!(params.expect(:id))
      add_breadcrumb I18n.t("breadcrumbs.admin.events.events"), admin_events_path
      add_breadcrumb @event.title, event_path(@event)
      add_breadcrumb I18n.t("breadcrumbs.admin.common.edit"), nil
    end

    def create
      @event = Event.new(event_params.merge(creator: Current.user))

      if @event.save
        redirect_to admin_events_path, notice: [ t(".created"), helpers.event_room_warning(@event) ].compact.join(" ")
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      @event = Event.find_by_param!(params.expect(:id))
      if @event.update(event_params)
        redirect_to event_path(@event), notice: [ t(".updated"), helpers.event_room_warning(@event) ].compact.join(" ")
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      event = Event.find_by_param!(params.expect(:id))
      if event.destroy
        respond_to do |format|
          format.html { redirect_to admin_events_path, notice: t(".destroyed_notice") }
          format.turbo_stream do
            flash.now[:notice] = t(".destroyed_notice")
            render turbo_stream: [
              turbo_stream.remove(dom_id(event)),
              turbo_stream.update("flash", partial: "shared/flash")
            ]
          end
        end
      else
        respond_to do |format|
          format.html { redirect_to admin_events_path, alert: event.errors.full_messages.to_sentence }
          format.turbo_stream do
            flash.now[:alert] = event.errors.full_messages.to_sentence
            render turbo_stream: turbo_stream.update("flash", partial: "shared/flash")
          end
        end
      end
    end

    private

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end

    def event_params
      params.expect(event: %i[name category summary description date ends_at location image
                              price_euros reduced_price_euros capacity ticketing_url status])
    end
  end
end
