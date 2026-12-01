# Account claims are replaced by the activation link (docs/domain/happy_path_flows.md §9).
class DropAccountClaims < ActiveRecord::Migration[8.1]
  def change
    drop_table :account_claims do |t|
      t.string :confirmation_token, null: false
      t.datetime :expires_at, null: false
      t.references :person, null: false, foreign_key: true
      t.string :status, default: "pending"
      t.references :user, foreign_key: true
      t.timestamps
      t.index :confirmation_token, unique: true
      t.index :status
    end
  end
end
