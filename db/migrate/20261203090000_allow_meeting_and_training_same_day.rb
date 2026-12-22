# frozen_string_literal: true

# One attendance per person and per day was the rule for everything. It now only holds for training
# (list_type 0); events and meetings allow one attendance per list and per day.
class AllowMeetingAndTrainingSameDay < ActiveRecord::Migration[8.1]
  def up
    add_column :attendances, :list_type, :integer, null: false, default: 0
    execute <<~SQL.squish
      UPDATE attendances SET list_type = COALESCE(
        (SELECT attendance_lists.list_type FROM attendance_lists WHERE attendance_lists.id = attendances.attendance_list_id), 0)
    SQL

    remove_index :attendances, name: "index_attendances_on_person_id_and_date"
    add_index :attendances, %i[person_id date], unique: true, where: "list_type = 0", name: "index_attendances_one_training_per_day"
    add_index :attendances, %i[person_id date attendance_list_id], unique: true, name: "index_attendances_once_per_list_and_day"
  end

  def down
    if select_value("SELECT 1 FROM attendances GROUP BY person_id, date HAVING COUNT(*) > 1 LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Some people have several attendances on the same day"
    end

    remove_index :attendances, name: "index_attendances_once_per_list_and_day"
    remove_index :attendances, name: "index_attendances_one_training_per_day"
    add_index :attendances, %i[person_id date], unique: true
    remove_column :attendances, :list_type
  end
end
