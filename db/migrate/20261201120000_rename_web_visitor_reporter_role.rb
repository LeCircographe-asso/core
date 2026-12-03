# frozen_string_literal: true

# The web_visitor role became no_role (code-only for users.system_role, an integer). Bug reports keep a
# string snapshot of the reporter's role, so their stored value follows.
class RenameWebVisitorReporterRole < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE bug_reports SET reporter_role = 'no_role' WHERE reporter_role = 'web_visitor'"
  end

  def down
    execute "UPDATE bug_reports SET reporter_role = 'web_visitor' WHERE reporter_role = 'no_role'"
  end
end
