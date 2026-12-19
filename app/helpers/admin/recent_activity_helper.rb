# frozen_string_literal: true

module Admin
  module RecentActivityHelper
    RECENT_ACTIVITY_ICONS = { event: "calendar-alt", room_booking: "door-open", import: "file-import" }.freeze

    def recent_activity_label(entry)
      details = entry.details
      details = details.merge(person: entry.record.full_name) if entry.record.is_a?(Person)
      t("admin.dashboard.recent_activity.#{entry.kind}", **details)
    end

    def recent_activity_path(entry)
      case entry.record
      when Person then admin_member_path(entry.record)
      when Event then event_path(entry.record)
      when RoomBooking then admin_room_booking_path(entry.record)
      when ImportRun then admin_import_run_path(entry.record)
      end
    end

    # Initiales pour une personne, icône pour le reste.
    def recent_activity_badge(entry)
      icon = RECENT_ACTIVITY_ICONS[entry.kind]
      return tag.i(class: "fas fa-#{icon}") if icon

      "#{entry.record.first_name&.first}#{entry.record.last_name&.first}".upcase.presence || "?"
    end
  end
end
