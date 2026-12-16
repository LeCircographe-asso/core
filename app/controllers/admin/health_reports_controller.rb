# frozen_string_literal: true

module Admin
  # Outil technique (super admin) : incohérences que le code ne devrait jamais laisser en base.
  # Les fiches d'adhérents à compléter sont sur la page Import/Export (Admin::PeopleReview).
  class HealthReportsController < BaseController
    require_permission "data_health.review"

    def index
      @checks = Admin::HealthReport.new.call.checks
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t("breadcrumbs.admin.health_reports.integrity_report"), nil
    end
  end
end
