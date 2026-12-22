# frozen_string_literal: true

# Small settings the team changes from the back office (first one: the WhatsApp group link).
class CreateSiteSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :site_settings do |t|
      t.string :key, null: false
      t.string :value
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :site_settings, :key, unique: true
  end
end
