# frozen_string_literal: true

module Attendances
  class Creator < BaseService
    attribute :person_id, :integer
    attribute :attendance_list_id, :integer
    attribute :contribution_id, :integer
    attribute :date, :date

    validates :person_id, presence: true

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      begin
        person = Person.find(person_id)
        return failure(I18n.t("services.errors.attendance_needs_membership", name: person.full_name)) unless person.member_on?(date || Date.current)

        # Decision of 2026-12-22: a closed or archived register takes no check-in until it is reopened.
        list = AttendanceList.find_by(id: attendance_list_id)
        return failure(I18n.t("services.errors.attendance_list_not_open", name: list.name)) if list && !list.open?

        attendance = Attendance.create!(
          person: person,
          attendance_list_id: attendance_list_id,
          contribution_id: contribution_id,
          recorded_by: Current.user,
          date: date || Date.current
        )

        ActiveSupport::Notifications.instrument(
          "attendance.created",
          attendance_id: attendance.id,
          person_id: person_id,
          attendance_list_id: attendance_list_id,
          contribution_id: contribution_id
        )

        success(attendance: attendance, message: "Attendance created successfully")
      rescue ActiveRecord::RecordNotFound => e
        failure(ErrorMessage.for(e))
      rescue ActiveRecord::RecordInvalid => e
        failure(ErrorMessage.for(e))
      rescue StandardError => e
        Rails.logger.error "[Attendances::Creator] Error: #{e.message}"
        Rails.logger.error "[Attendances::Creator] Backtrace: #{e.backtrace.first(5).join('\n')}"
        failure(ErrorMessage.for(e))
      end
    end
  end
end
