# frozen_string_literal: true

module Admin
  # Arbitrage d'une ligne en conflit depuis le rapport d'import.
  class ImportRowsController < BaseController
    require_permission "imports.run"

    def update
      row = ImportRow.find(params.expect(:id))
      result = Imports::ConflictResolution.new(row: row, decision: params[:decision], person_id: params[:person_id],
                                               by: Current.user).call

      flash[result.success? ? :notice : :alert] = result.message
      redirect_to admin_import_run_path(row.import_run, filter: "rejected"), status: :see_other
    end
  end
end
