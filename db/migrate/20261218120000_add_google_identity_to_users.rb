# frozen_string_literal: true

# "Continuer avec Google" (docs/domain/happy_path_flows.md §10): the account remembers the Google
# identity (provider + stable uid), never the Google email, which can change on Google's side.
class AddGoogleIdentityToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :provider, :string
    add_column :users, :uid, :string
    add_index :users, %i[provider uid], unique: true
  end
end
