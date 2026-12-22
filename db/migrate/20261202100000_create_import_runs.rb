# Lot 1 (S1–S3) : rapport d'import persistant. Un lancement (import_runs) garde le fichier, l'auteur et
# les compteurs ; chaque ligne (import_rows) garde sa donnée d'origine, son résultat et l'arbitrage.
class CreateImportRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :import_runs do |t|
      t.references :user, null: false, foreign_key: true
      t.string :filename, null: false
      t.integer :status, default: 0, null: false
      t.integer :total_rows, default: 0, null: false
      t.integer :processed_rows, default: 0, null: false
      t.string :error_message
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end

    create_table :import_rows do |t|
      t.references :import_run, null: false, foreign_key: true
      t.integer :line_number, null: false
      t.integer :status, null: false
      t.string :message
      t.json :data, null: false, default: {}
      t.json :conflicting_person_ids, null: false, default: []
      t.references :person, foreign_key: true
      t.references :resolved_by_user, foreign_key: { to_table: :users }
      t.datetime :resolved_at
      t.timestamps
    end
    add_index :import_rows, %i[import_run_id status]
    add_index :import_rows, %i[import_run_id line_number], unique: true
  end
end
