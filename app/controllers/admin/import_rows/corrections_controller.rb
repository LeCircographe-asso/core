# frozen_string_literal: true

module Admin
  module ImportRows
    # Corriger une ligne refusée (erreur ou conflit) depuis le rapport d'import, puis la réimporter.
    class CorrectionsController < BaseController
      require_permission "imports.run"

      FIELDS = (Imports::MemberRow::COLUMNS.keys - %i[row_index]).map(&:to_s).freeze

      before_action :set_row

      def edit
        add_breadcrumbs
      end

      def update
        result = Imports::RowCorrection.new(row: @row, data: params.expect(correction: FIELDS), by: Current.user).call
        if result.success?
          redirect_to admin_import_run_path(@row.import_run, filter: "rejected"), notice: result.message, status: :see_other
        else
          flash.now[:alert] = result.message
          add_breadcrumbs
          render :edit, status: :unprocessable_content
        end
      end

      private

      def set_row
        @row = ImportRow.find(params.expect(:import_row_id))
        redirect_to admin_import_run_path(@row.import_run), alert: t("admin.import_rows.corrections.not_rejected"), status: :see_other unless @row.rejected?
      end

      def add_breadcrumbs
        add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
        add_breadcrumb t("admin.imports.index.title"), admin_imports_path
        add_breadcrumb @row.import_run.filename, admin_import_run_path(@row.import_run, filter: "rejected")
        add_breadcrumb t("admin.import_rows.corrections.edit.title", line: @row.line_number), nil
      end
    end
  end
end
