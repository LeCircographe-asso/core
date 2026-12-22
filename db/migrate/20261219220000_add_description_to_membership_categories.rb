# frozen_string_literal: true

# What a membership gives access to, in the admin's words. Additive.
class AddDescriptionToMembershipCategories < ActiveRecord::Migration[8.1]
  # Plain model: the migration must not depend on app code that may change later.
  class MigrationCategory < ActiveRecord::Base
    self.table_name = "membership_categories"
  end

  def up
    add_column :membership_categories, :description, :string
    MigrationCategory.reset_column_information
    { "basic" => "Accès de base à l'association",
      "circus" => "Accès aux entraînements, donne droit aux cotisations",
      "event" => "Pour un événement particulier" }.each do |key, text|
      MigrationCategory.where(key: key).find_each { |category| category.update!(description: text) }
    end
  end

  def down
    execute "ALTER TABLE membership_categories DROP COLUMN description"
  end
end
