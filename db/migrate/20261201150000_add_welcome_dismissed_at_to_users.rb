class AddWelcomeDismissedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :welcome_dismissed_at, :datetime
  end
end
