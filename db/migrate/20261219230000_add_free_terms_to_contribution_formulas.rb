# frozen_string_literal: true

# How long a formula lasts, as data: "90 day", "1 year", or nothing (never expires), and whether it can be
# lent. `sessions_count` already said how many sessions; it now does so for every formula. Additive: the old
# `duration` column stays filled, so the previous release keeps working during a deploy.
class AddFreeTermsToContributionFormulas < ActiveRecord::Migration[8.1]
  # Plain model: the migration must not depend on app code that may change later.
  class MigrationFormula < ActiveRecord::Base
    self.table_name = "contribution_formulas"
  end

  DAY, TRIMESTER, ANNUAL, PACK = 0, 1, 2, 3

  def up
    add_column :contribution_formulas, :duration_value, :integer
    add_column :contribution_formulas, :duration_unit, :string
    add_column :contribution_formulas, :lendable, :boolean, default: false, null: false
    MigrationFormula.reset_column_information

    # What the code did with each of them, whatever its sessions_count said.
    MigrationFormula.where(duration: DAY).find_each { |formula| formula.update!(duration_value: 1, duration_unit: "day", sessions_count: 1) }
    MigrationFormula.where(duration: TRIMESTER).find_each { |formula| formula.update!(duration_value: 90, duration_unit: "day", sessions_count: nil) }
    MigrationFormula.where(duration: ANNUAL).find_each { |formula| formula.update!(duration_value: 1, duration_unit: "year", sessions_count: nil) }
    MigrationFormula.where(duration: PACK).find_each { |formula| formula.update!(lendable: true, sessions_count: formula.sessions_count || 10) }
  end

  def down
    %w[duration_value duration_unit lendable].each { |column| execute "ALTER TABLE contribution_formulas DROP COLUMN #{column}" }
  end
end
