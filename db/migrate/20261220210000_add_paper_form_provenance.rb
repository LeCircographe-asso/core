# frozen_string_literal: true

# Where a row typed from a paper form comes from: the number written on the form (which also makes the
# import safe to run twice), the source and the day of the import. Null for everything else.
# One form is one membership and at most one contribution, but several attendances.
class AddPaperFormProvenance < ActiveRecord::Migration[8.1]
  TABLES = %i[memberships contributions attendances].freeze

  def change
    TABLES.each do |table|
      add_column table, :legacy_number, :string
      add_column table, :import_source, :string
      add_column table, :imported_at, :datetime
      add_index table, :legacy_number, unique: table != :attendances
    end
  end
end
