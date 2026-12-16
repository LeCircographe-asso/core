# frozen_string_literal: true

module Admin
  # Rapport d'un import : avancement, lignes par statut, export CSV des lignes à reprendre.
  class ImportRunsController < BaseController
    require_permission "imports.run"

    FILTERS = [ *ImportRow::OUTCOMES.keys, "all" ].freeze

    def show
      @run = ImportRun.find(params.expect(:id))
      respond_to do |format|
        format.html do
          @filter = FILTERS.include?(params[:filter]) ? params[:filter] : default_filter
          @pagy, @rows = pagy(filtered_rows)
          add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
          add_breadcrumb t("admin.imports.index.title"), admin_imports_path
          add_breadcrumb @run.filename, nil
        end
        format.csv do
          send_data Imports::RejectedRowsCsv.new(@run).to_csv, filename: "import-#{@run.id}-a-reprendre.csv", type: "text/csv"
        end
      end
    end

    private

    def default_filter
      @run.import_rows.rejected.exists? ? "rejected" : "added"
    end

    def filtered_rows
      rows = @run.import_rows.includes(:person, :resolved_by_user)
      @filter == "all" ? rows : rows.where(status: ImportRow::OUTCOMES.fetch(@filter))
    end
  end
end
