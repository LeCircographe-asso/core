# frozen_string_literal: true

module Admin
  # Rapport d'un import : avancement, lignes par statut, export CSV des lignes à reprendre.
  class ImportRunsController < BaseController
    require_permission "imports.run"
    require_permission "stored_data.delete", only: :file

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

    # DELETE: the uploaded file only. The run and its rows stay as the trace of the import.
    def file
      run = ImportRun.find(params.expect(:id))
      DataRetention.delete!(run, by: Current.user)
      redirect_to admin_import_run_path(run), notice: t("admin.stored_data.deleted"), status: :see_other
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
