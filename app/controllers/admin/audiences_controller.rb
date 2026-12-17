# frozen_string_literal: true

module Admin
  # Fréquentation du site public (super admin), lue dans Umami.
  class AudiencesController < BaseController
    require_permission "audience.read"

    def show
      @report = Admin::AudienceReport.new(site: params[:site], period: params[:period]).call
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t("admin.audiences.show.title"), nil
    end
  end
end
