# frozen_string_literal: true

# Sent to the super admins of the database in use: empty when there is none.
class BackupMailerPreview < ActionMailer::Preview
  def snapshot_failed = BackupMailer.snapshot_failed([ "gdrive-crypt:staging : rclone failed: quota exceeded" ])
end
