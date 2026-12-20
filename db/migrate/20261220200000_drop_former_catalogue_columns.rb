# frozen_string_literal: true

# Last step of the flexible catalogue: what "Basic / Circus", "standard / reduced" and "day / trimester /
# annual / pack 10" meant now lives in membership_categories, rates and the terms of each formula. The
# previous release no longer reads these columns, it only fills them.
class DropFormerCatalogueColumns < ActiveRecord::Migration[8.1]
  def up
    %i[category rate_kind].each { |column| remove_index :membership_types, column }
    %w[category rate_kind].each { |column| execute "ALTER TABLE membership_types DROP COLUMN #{column}" }

    # SQLite refuses to drop a column held by a foreign key: this small table is rebuilt once.
    remove_foreign_key :contribution_formulas, :membership_types
    remove_index :contribution_formulas, name: "idx_contribution_formulas_type_duration"
    %i[membership_type_id duration rate_kind].each { |column| remove_index :contribution_formulas, column }
    %w[membership_type_id duration rate_kind validity_days].each { |column| execute "ALTER TABLE contribution_formulas DROP COLUMN #{column}" }
  end

  def down
    add_column :membership_types, :category, :integer, null: false, default: 0
    add_column :membership_types, :rate_kind, :string, null: false, default: "standard"
    add_column :contribution_formulas, :validity_days, :integer
    add_column :contribution_formulas, :rate_kind, :string, null: false, default: "standard"
    add_column :contribution_formulas, :duration, :integer, null: false, default: 0
    add_column :contribution_formulas, :membership_type_id, :bigint
    fill
    %i[category rate_kind].each { |column| add_index :membership_types, column }
    %i[duration rate_kind membership_type_id].each { |column| add_index :contribution_formulas, column }
    add_index :contribution_formulas, %i[membership_type_id duration], name: "idx_contribution_formulas_type_duration"
    change_column_default :membership_types, :category, from: 0, to: nil
    change_column_default :contribution_formulas, :duration, from: 0, to: nil
    change_column_null :contribution_formulas, :membership_type_id, false
    add_foreign_key :contribution_formulas, :membership_types
  end

  private

  def fill
    execute <<~SQL.squish
      UPDATE membership_types SET category = (SELECT CASE WHEN c.key = 'event' THEN 2 WHEN c.opens_training THEN 1 ELSE 0 END
                                              FROM membership_categories c WHERE c.id = membership_types.membership_category_id)
    SQL
    %w[membership_types contribution_formulas].each do |table|
      execute "UPDATE #{table} SET rate_kind = 'reduced' WHERE rate_id IN (SELECT id FROM rates WHERE requires_reason)"
    end
    execute <<~SQL.squish
      UPDATE contribution_formulas SET
        duration = CASE WHEN duration_value = 1 AND duration_unit = 'day' AND sessions_count = 1 THEN 0 WHEN sessions_count IS NOT NULL THEN 3
                        WHEN duration_value * (CASE duration_unit WHEN 'year' THEN 365 WHEN 'month' THEN 30.5 ELSE 1 END) < 365 THEN 1 ELSE 2 END,
        membership_type_id = (SELECT MIN(t.id) FROM membership_types t JOIN membership_categories c ON c.id = t.membership_category_id
                              WHERE c.opens_training AND t.effective_until IS NULL)
    SQL
  end
end
