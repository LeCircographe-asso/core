# frozen_string_literal: true

module Admin
  class AttendancesController < BaseController
    RESULTS_LIMIT = 20

    before_action :set_attendance, only: :destroy
    before_action :set_breadcrumbs, only: %i[index new]

    def index
      @attendances = Attendance.includes(:person)

      # Filtres
      @attendances = @attendances.where(person_id: params[:person_id]) if params[:person_id].present?

      @attendances = @attendances.where(date: params[:date]) if params[:date].present?

      @attendances = @attendances.today if params[:today].present?

      # Search by person name/email
      if params[:search].present?
        @attendances = @attendances.where(person_id: Person.search_by_contact(params[:search]).select(:id))
      end

      # Pagination
      @pagy, @attendances = pagy(@attendances.order(date: :desc), limit: 20)

      add_breadcrumb I18n.t("breadcrumbs.admin.attendances.management"), nil
    end

    def new
      @attendance_list = AttendanceList.find(params.expect(:attendance_list_id)) if params[:attendance_list_id]

      @query = params[:q].to_s.strip
      found = PersonNameSearch.call(query: @query, exclude_ids: @attendance_list&.attendances&.pluck(:person_id), limit: RESULTS_LIMIT + 1)
                              .merge(Person.active).includes(:memberships).to_a
      @people = found.first(RESULTS_LIMIT)
      @more_results = found.size > RESULTS_LIMIT

      if @attendance_list
        add_breadcrumb I18n.t("breadcrumbs.admin.attendance_lists.lists"), admin_attendance_lists_path
        add_breadcrumb @attendance_list.name, admin_attendance_list_path(@attendance_list)
      else
        add_breadcrumb I18n.t("breadcrumbs.admin.attendances.management"), admin_attendances_path
      end
      add_breadcrumb I18n.t("breadcrumbs.admin.attendances.new_attendance"), nil
    end

    def create
      attendance_list_id = attendance_params[:attendance_list_id].presence || params[:attendance_list_id].presence
      result = record_attendance(attendance_list_id && AttendanceList.find(attendance_list_id))

      # Back to the search: an empty one for the next person, the same one after a refusal.
      if result.success?
        redirect_to search_path(attendance_list_id), notice: t(".success", name: result.attendance.person.full_name)
      else
        redirect_to search_path(attendance_list_id, q: params[:q].presence), alert: result.message
      end
    end

    def destroy
      redirect_target = @attendance.attendance_list_id ? admin_attendance_list_path(@attendance.attendance_list_id) : admin_attendances_path

      result = AttendanceManagement::AttendanceRemover.new(
        attendance_id: @attendance.id,
        deleted_by_id: Current.user.id
      ).call

      if result.success?
        redirect_to redirect_target, notice: t(".destroyed")
      else
        redirect_to redirect_target, alert: result.message
      end
    end

    private

    # Training follows the same rules as the member page (a session is used). An event or a meeting only
    # needs a membership: no contribution is involved.
    def record_attendance(list)
      person_id = attendance_params[:person_id]

      if list.nil? || list.training?
        AttendanceManagement::CheckInService.new(
          person_id: person_id,
          contribution_id: attendance_params[:contribution_id].presence,
          attendance_list_id: list&.id,
          attendance_list_date: attendance_params[:date].presence
        ).call
      else
        AttendanceManagement::AttendanceCreator.new(person_id: person_id, attendance_list_id: list.id, date: list.start_date.to_date).call
      end
    end

    def search_path(attendance_list_id, **)
      attendance_list_id ? new_admin_attendance_list_attendance_path(attendance_list_id, **) : new_admin_attendance_path(**)
    end

    def set_attendance
      @attendance = Attendance.find(params.expect(:id))
    end

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end

    def attendance_params
      params.expect(attendance: %i[person_id date contribution_id attendance_list_id notes])
    end
  end
end
