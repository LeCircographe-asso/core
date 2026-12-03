class AddAccountInvitationSentAtToPeople < ActiveRecord::Migration[8.1]
  def change
    add_column :people, :account_invitation_sent_at, :datetime
  end
end
