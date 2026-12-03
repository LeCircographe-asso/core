# frozen_string_literal: true

module AttendanceManagement
  class AttendanceCreator < BaseService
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

        attendance = Attendance.create!(
          person: person,
          attendance_list_id: attendance_list_id,
          contribution_id: contribution_id,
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
        failure("Person or Event not found: #{e.message}")
      rescue ActiveRecord::RecordInvalid => e
        failure("Validation error: #{e.message}")
      rescue StandardError => e
        Rails.logger.error "[AttendanceCreator] Error: #{e.message}"
        Rails.logger.error "[AttendanceCreator] Backtrace: #{e.backtrace.first(5).join('\n')}"
        failure("Error creating attendance: #{e.message}")
      end
    end
  end
end
