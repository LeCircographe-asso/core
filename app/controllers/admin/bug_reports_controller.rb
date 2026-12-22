# frozen_string_literal: true

module Admin
  class BugReportsController < BaseController
    require_permission "bug_reports.review"
    require_permission "stored_data.delete", only: :destroy
    before_action :set_bug_report, only: %i[update destroy]

    # "open" (what is left to handle) is the default; an unknown value falls back to it.
    STATUS_FILTERS = [ "open", *BugReport.statuses.keys, "all" ].freeze

    def index
      @status = STATUS_FILTERS.include?(params[:status]) ? params[:status] : "open"
      @kind = params[:kind] if BugReport::KINDS.include?(params[:kind])

      # Each row of filters counts what it would show with the other one left as it is.
      @status_counts = status_counts(BugReport.of_kind(@kind))
      @kind_counts = [ nil, *BugReport::KINDS ].index_with { |kind| BugReport.with_status_filter(@status).of_kind(kind).count }

      @closable_count = BugReport.new_report.of_kind("not_found").count if @kind == "not_found" && @status.in?(%w[open new_report])

      reports = BugReport.with_status_filter(@status).of_kind(@kind)
      @pagy, @bug_reports = pagy(reports.includes(:person, updated_by_user: :person).with_attached_screenshot.ordered, limit: 20)

      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb I18n.t("admin.bug_reports.breadcrumb"), nil
    end

    def update
      @bug_report.update!(status: params[:status], updated_by_user: current_user)
      redirect_to filtered_list_path, notice: t(".success")
    rescue ArgumentError
      # enum lève ArgumentError (pas ActiveRecord::RecordInvalid) sur une valeur hors liste —
      # le <select> n'en propose jamais, mais une requête PATCH forgée à la main ne doit pas
      # planter en 500 pour autant.
      redirect_to filtered_list_path, alert: t(".invalid_status")
    end

    def destroy
      DataRetention.delete!(@bug_report, by: Current.user)
      redirect_to filtered_list_path, notice: t("admin.stored_data.deleted"), status: :see_other
    end

    # Mostly bots trying addresses. Only the new ones: a report in progress is being looked at by someone.
    def close_not_found
      count = BugReport.new_report.of_kind("not_found")
                       .update_all(status: :wont_fix, updated_by_user_id: current_user.id, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      redirect_to admin_bug_reports_path(kind: "not_found"), notice: t(".success", count: count)
    end

    private

    def set_bug_report
      @bug_report = BugReport.find(params.expect(:id))
    end

    def filtered_list_path
      admin_bug_reports_path(status: params[:filter_status], kind: params[:filter_kind])
    end

    def status_counts(scope)
      counts = scope.group(:status).count
      open_count = counts.values_at(*BugReport::OPEN_STATUSES).compact.sum
      { "open" => open_count, **BugReport.statuses.keys.index_with { |status| counts.fetch(status, 0) }, "all" => counts.values.sum }
    end
  end
end
