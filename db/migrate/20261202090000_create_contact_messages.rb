# Lot 2 (C1) : chaque message du formulaire de contact est conservé, puis notifié par email.
class CreateContactMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :contact_messages do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.string :category, null: false
      t.text :body, null: false
      t.integer :status, default: 0, null: false
      t.references :person, foreign_key: true
      t.references :handled_by_user, foreign_key: { to_table: :users }
      t.datetime :handled_at
      t.timestamps
    end
    add_index :contact_messages, :status
    add_index :contact_messages, :email
    add_index :contact_messages, :created_at
  end
end
