# frozen_string_literal: true

module Admin
  class BugReportsController < BaseController
    require_permission "bug_reports.review"
    before_action :set_bug_report, only: :update

    def index
      @bug_reports = BugReport.includes(:person, updated_by_user: :person).ordered

      @bug_reports = @bug_reports.where(status: params[:status]) if params[:status].present?
      @bug_reports = @bug_reports.where(source: params[:source]) if params[:source].present?

      @pagy, @bug_reports = pagy(@bug_reports, items: 20)

      @widget_setting = BugReportWidgetSetting.current

      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb I18n.t("admin.bug_reports.breadcrumb"), nil
    end

    def update
      @bug_report.update!(status: params[:status], updated_by_user: current_user)
      redirect_to admin_bug_reports_path(status: params[:filter_status], source: params[:filter_source]), notice: t(".success")
    rescue ArgumentError
      # enum lève ArgumentError (pas ActiveRecord::RecordInvalid) sur une valeur hors liste —
      # le <select> n'en propose jamais, mais une requête PATCH forgée à la main ne doit pas
      # planter en 500 pour autant.
      redirect_to admin_bug_reports_path(status: params[:filter_status], source: params[:filter_source]),
                  alert: t(".invalid_status")
    end

    private

    def set_bug_report
      @bug_report = BugReport.find(params.expect(:id))
    end
  end
end
