# Lot 1 (H5) : années couvertes par un import, déduites des préfixes de numéro (25C… → 2025).
class AddYearsToImportRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :import_runs, :years, :json, null: false, default: []
  end
end
