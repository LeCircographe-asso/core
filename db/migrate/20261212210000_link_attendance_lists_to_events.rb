# frozen_string_literal: true

# An event has at most one attendance list. Existing lists keep no event.
class LinkAttendanceListsToEvents < ActiveRecord::Migration[8.1]
  def change
    add_reference :attendance_lists, :event, null: true, foreign_key: true, index: { unique: true }
  end
end
