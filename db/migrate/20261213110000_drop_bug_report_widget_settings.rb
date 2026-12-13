# frozen_string_literal: true

# The widget switch lives in feature_flag_changes since 20261212230000 (enabled state copied there).
# Rolling back recreates the empty table, not its rows.
class DropBugReportWidgetSettings < ActiveRecord::Migration[8.1]
  def change
    drop_table :bug_report_widget_settings do |t|
      t.boolean :enabled, default: false, null: false
      t.references :updated_by_user, foreign_key: { to_table: :users }
      t.timestamps
    end
  end
end
