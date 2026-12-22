# frozen_string_literal: true

# Append-only log of the switches flipped from /admin/feature_flags: the latest row of a flag is
# its state, no row means the server default. Carries over the bug report widget setting; its old
# table is left in place (unused) and can be dropped in a later release.
class CreateFeatureFlagChanges < ActiveRecord::Migration[8.1]
  def up
    create_table :feature_flag_changes do |t|
      t.string :flag, null: false
      t.boolean :enabled, null: false
      t.references :changed_by_user, foreign_key: { to_table: :users }
      t.datetime :created_at, null: false
      t.index %i[flag id]
    end

    execute <<~SQL.squish
      INSERT INTO feature_flag_changes (flag, enabled, changed_by_user_id, created_at)
      SELECT 'bug_report_widget', enabled, updated_by_user_id, updated_at
      FROM bug_report_widget_settings WHERE enabled = 1
    SQL
  end

  def down
    drop_table :feature_flag_changes
  end
end
