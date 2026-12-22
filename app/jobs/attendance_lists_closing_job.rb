# frozen_string_literal: true

# Closes the registers whose day is over (decision of 2026-12-22). A closed register refuses check-ins
# (Attendances::Creator); before this job nothing closed one, and last week's register still took them.
class AttendanceListsClosingJob < ApplicationJob
  queue_as :default

  def perform
    closed = AttendanceList.close_finished!
    Rails.logger.info("[AttendanceListsClosingJob] #{closed.size} registers closed")
  end
end
