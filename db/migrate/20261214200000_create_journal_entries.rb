# frozen_string_literal: true

# Journal of sensitive actions, written from the events the services already instrument.
# Rows are never updated: only created_at.
class CreateJournalEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :journal_entries do |t|
      t.string :event, null: false
      t.string :audience, null: false, default: "admin"
      t.references :actor, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :person, foreign_key: { on_delete: :nullify }
      t.json :data, null: false, default: {}
      t.datetime :created_at, null: false
    end

    add_index :journal_entries, [ :audience, :created_at ]
    add_index :journal_entries, :event
  end
end
