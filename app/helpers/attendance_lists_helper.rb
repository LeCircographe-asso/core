# frozen_string_literal: true

module AttendanceListsHelper
  # A training register is the register of a day (decision of 2026-12-22): the hours stored on it are
  # only a default and gate nothing, so they are not shown. Event and meeting registers keep theirs.
  def register_start(list)
    list.training? ? l(list.start_date.to_date, format: :long) : l(list.start_date, format: "%d/%m/%Y %H:%M")
  end

  def register_end(list)
    list.training? ? t("admin.attendance_lists.whole_day") : l(list.end_date, format: "%d/%m/%Y %H:%M")
  end
end
