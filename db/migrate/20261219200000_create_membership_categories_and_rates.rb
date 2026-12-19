# frozen_string_literal: true

# First step of the flexible catalogue: what "Basic / Circus" and "standard / reduced" mean becomes data.
# Additive only. The former columns (category, rate_kind) stay and stay filled, so the previous release
# keeps working during a deploy or after a rollback. Plain integer columns, without a database foreign
# key: adding one would make SQLite rebuild membership_types, which every sold membership points to.
class CreateMembershipCategoriesAndRates < ActiveRecord::Migration[8.1]
  # Plain models: the migration must not depend on app code that may change later.
  class MigrationCategory < ActiveRecord::Base
    self.table_name = "membership_categories"
  end

  class MigrationRate < ActiveRecord::Base
    self.table_name = "rates"
  end

  # Value stored in membership_types.category => row.
  CATEGORIES = {
    0 => { key: "basic", name: "Basique", opens_training: false, visits_training: true, sold_at_events: true, rank: 0 },
    1 => { key: "circus", name: "Cirque", opens_training: true, visits_training: false, sold_at_events: false, rank: 10 },
    2 => { key: "event", name: "Événement", opens_training: false, visits_training: false, sold_at_events: false, rank: 0 }
  }.freeze
  # The key is also what rate_kind stores.
  RATES = [
    { key: "standard", name: "Plein", requires_reason: false, rank: 0 },
    { key: "reduced", name: "Réduit", requires_reason: true, rank: 10 }
  ].freeze

  def up
    create_table :membership_categories do |t|
      t.string :key, index: { unique: true }
      t.string :name, null: false
      t.boolean :opens_training, null: false, default: false
      t.boolean :visits_training, null: false, default: false
      t.boolean :sold_at_events, null: false, default: false
      t.integer :rank, null: false, default: 0
      t.timestamps
    end

    create_table :rates do |t|
      t.string :key, index: { unique: true }
      t.string :name, null: false
      t.boolean :requires_reason, null: false, default: false
      t.integer :rank, null: false, default: 0
      t.timestamps
    end

    add_column :membership_types, :membership_category_id, :integer
    add_column :membership_types, :rate_id, :integer
    add_column :contribution_formulas, :rate_id, :integer
    add_index :membership_types, :membership_category_id
    add_index :membership_types, :rate_id
    add_index :contribution_formulas, :rate_id

    fill
  end

  def down
    remove_index :contribution_formulas, :rate_id
    remove_index :membership_types, :rate_id
    remove_index :membership_types, :membership_category_id
    # One raw DROP COLUMN each: remove_column copies the whole table on SQLite.
    execute "ALTER TABLE contribution_formulas DROP COLUMN rate_id"
    execute "ALTER TABLE membership_types DROP COLUMN rate_id"
    execute "ALTER TABLE membership_types DROP COLUMN membership_category_id"
    drop_table :rates
    drop_table :membership_categories
  end

  private

  def fill
    [ MigrationCategory, MigrationRate ].each(&:reset_column_information)

    CATEGORIES.each do |stored, attributes|
      category = MigrationCategory.create!(attributes)
      execute "UPDATE membership_types SET membership_category_id = #{category.id} WHERE category = #{stored}"
    end

    RATES.each do |attributes|
      rate = MigrationRate.create!(attributes)
      %w[membership_types contribution_formulas].each do |table|
        execute "UPDATE #{table} SET rate_id = #{rate.id} WHERE rate_kind = '#{rate.key}'"
      end
    end
  end
end
