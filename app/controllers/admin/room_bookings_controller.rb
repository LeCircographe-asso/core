# frozen_string_literal: true

module Admin
  # Demandes de réservation de la salle, réservées à room_bookings.manage : un bénévole ne traite pas
  # les demandes des compagnies (règle du 2026-12-17). Il voit seulement le planning, pour savoir à
  # l'accueil si la salle est prise : réservations confirmées, sans lien vers les demandes.
  class RoomBookingsController < BaseController
    FILTERS = %w[open confirmed past closed all].freeze

    before_action :ensure_room_booking_enabled
    require_permission "room_bookings.manage", except: :planning
    before_action :set_room_booking, only: %i[show edit update notify_requester]
    before_action :set_breadcrumbs

    def index
      @filter = FILTERS.include?(params[:filter]) ? params[:filter] : "open"
      @pagy, @room_bookings = pagy(filtered_bookings)
    end

    def show; end

    # Une semaine de la salle (?week=AAAA-MM-JJ, n'importe quel jour de la semaine), celle d'aujourd'hui sinon.
    def planning
      @can_manage = Current.user.can?("room_bookings.manage")
      @planning = RoomPlanning.week_of(requested_week, statuses: (%w[confirmed] unless @can_manage))
    end

    def new
      contact_message = ContactMessage.find_by(id: params[:contact_message_id])
      return redirect_to admin_room_booking_path(contact_message.room_booking) if contact_message&.room_booking

      @room_booking = contact_message ? RoomBooking.new_from(contact_message) : RoomBooking.new
    end

    def edit; end

    def create
      @room_booking = RoomBooking.new(contact_message_id: params[:contact_message_id])

      if @room_booking.review(room_booking_params, by: Current.user)
        redirect_to admin_room_booking_path(@room_booking), notice: success_notice
      else
        render :new, status: :unprocessable_content
      end
    end

    def update
      if @room_booking.review(room_booking_params, by: Current.user)
        redirect_to admin_room_booking_path(@room_booking), notice: success_notice, status: :see_other
      else
        render :edit, status: :unprocessable_content
      end
    end

    # Bouton de la fiche : (r)envoie l'email du statut actuel, par exemple après avoir décoché la case.
    def notify_requester
      if @room_booking.notify_requester!(note: requester_note)
        redirect_to admin_room_booking_path(@room_booking), notice: notified_notice, status: :see_other
      else
        redirect_to admin_room_booking_path(@room_booking), alert: t(".failed"), status: :see_other
      end
    end

    private

    # Case « Prévenir le demandeur » (cochée par défaut) : l'email part si le statut vient de changer
    # vers confirmée, refusée ou annulée. Un mot écrit pour rien est signalé, pas perdu en silence.
    def success_notice
      notified = params[:notify_requester] == "1" && @room_booking.saved_change_to_status? &&
                 RoomBooking::STATUS_CHANGE_EMAIL_STATUSES.include?(@room_booking.status) &&
                 @room_booking.notify_requester!(note: requester_note)
      note_notice = t("admin.room_bookings.note_not_sent") if requester_note && !notified
      [ t(".success"), (notified_notice if notified), note_notice ].compact.join(" ")
    end

    # Les retours à la ligne d'un formulaire comptent double (CRLF) : ramenés à un, comme maxlength.
    def requester_note
      params[:requester_note].to_s.gsub("\r\n", "\n").strip.first(RoomBooking::REQUESTER_NOTE_MAX_LENGTH).presence
    end

    def notified_notice
      t("admin.room_bookings.notified", email: @room_booking.contact_email,
                                        status: t("room_bookings.statuses.#{@room_booking.status}"))
    end

    def ensure_room_booking_enabled
      return if FeatureFlag.enabled?(:room_booking)

      redirect_to admin_dashboard_index_path, alert: t("admin.room_bookings.disabled"), status: :see_other
    end

    def filtered_bookings
      scope = RoomBooking.chronological
      case @filter
      when "open" then scope.open_requests.not_over
      when "confirmed" then scope.confirmed.not_over
      when "past" then RoomBooking.over.order(starts_on: :desc, id: :desc)
      when "closed" then scope.closed
      else scope
      end
    end

    def requested_week
      Date.iso8601(params[:week].to_s)
    rescue Date::Error
      Date.current
    end

    def set_room_booking
      @room_booking = RoomBooking.find(params.expect(:id))
    end

    def set_breadcrumbs
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      if Current.user.can?("room_bookings.manage")
        add_breadcrumb t("admin.room_bookings.index.title"), (admin_room_bookings_path unless action_name == "index")
      end
      add_breadcrumb t("admin.room_bookings.planning.title"), nil if action_name == "planning"
      add_breadcrumb @room_booking.project_name_was, nil if @room_booking
    end

    def room_booking_params
      params.expect(room_booking: [
        :project_name, :contact_name, :contact_email, :description, :participants_count, :technical_needs,
        :starts_on, :ends_on, :daily_start_time, :daily_end_time, :status, :internal_notes, :agreed_price_euros, :allow_overlap,
        { days_attributes: [ %i[id date start_time end_time unused _destroy] ] }
      ])
    end
  end
end
