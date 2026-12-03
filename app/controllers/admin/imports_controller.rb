# frozen_string_literal: true

module Admin
  # Page Import/Export : envoi d'un fichier (traité en arrière-plan) et historique des imports.
  class ImportsController < BaseController
    require_permission "imports.run"

    def index
      @import_runs = ImportRun.recent.includes(:user).limit(20)
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t("admin.imports.index.title"), nil
    end

    def create
      file = params[:csv_file]
      return redirect_to(admin_imports_path, alert: t(".file_required"), status: :see_other) if file.blank?

      run = ImportRun.create!(user: Current.user, filename: file.original_filename, file: file)
      Imports::MemberImportJob.perform_later(run)
      redirect_to admin_import_run_path(run), status: :see_other
    end
  end
end
