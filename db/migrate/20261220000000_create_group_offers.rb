# frozen_string_literal: true

# One price for several memberships bought together ("Family of 4: 25 €"). Additive: each person still gets
# their own membership, and the payment remembers the offer. The column on `payments` has no foreign key, so
# that SQLite does not copy that table.
class CreateGroupOffers < ActiveRecord::Migration[8.1]
  def up
    create_table :group_offers do |t|
      t.string :name, null: false
      t.references :membership_category, null: false, foreign_key: true
      t.integer :people_count, null: false
      t.integer :price_cents, null: false
      t.integer :version, null: false, default: 1
      t.date :effective_from, null: false
      t.date :effective_until
      t.text :change_reason
      t.integer :created_by_user_id
      t.timestamps
      t.index %i[name version], unique: true
    end
    add_column :payments, :group_offer_id, :integer
    add_index :payments, :group_offer_id
  end

  def down
    remove_index :payments, :group_offer_id
    execute "ALTER TABLE payments DROP COLUMN group_offer_id"
    drop_table :group_offers
  end
end
