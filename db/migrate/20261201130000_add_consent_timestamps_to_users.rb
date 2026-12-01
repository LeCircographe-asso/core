# frozen_string_literal: true

# Preuve du consentement (CGU, politique de confidentialité) : jusqu'ici une simple case à
# cocher non enregistrée, jamais demandée aux comptes créés par un admin.
class AddConsentTimestampsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :terms_accepted_at, :datetime
    add_column :users, :privacy_accepted_at, :datetime
  end
end
