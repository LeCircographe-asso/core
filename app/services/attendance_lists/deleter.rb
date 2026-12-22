# frozen_string_literal: true

module AttendanceLists
  class Deleter < BaseService
    attribute :attendance_list_id, :integer
    attribute :deleted_by_id, :integer

    validates :attendance_list_id, presence: true
    validates :deleted_by_id, presence: true

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      begin
        attendance_list = AttendanceList.find(attendance_list_id)
        User.find(deleted_by_id)

        ActiveRecord::Base.transaction do
          attendances_count = attendance_list.attendances.count
          sessions_refunded = refund_sessions!(attendance_list)
          attendance_list.destroy!

          # Instrumentation pour audit
          ActiveSupport::Notifications.instrument(
            "attendance_list.deleted",
            attendance_list_id: attendance_list.id,
            name: attendance_list.name,
            attendances: attendances_count,
            sessions_refunded: sessions_refunded,
            deleted_by_id: deleted_by_id
          )

          success(message: "La liste a été supprimée avec succès.")
        end
      rescue ActiveRecord::RecordNotFound => e
        failure(ErrorMessage.for(e))
      rescue StandardError => e
        Rails.logger.error "[AttendanceLists::Deleter] Error: #{e.message}"
        failure(ErrorMessage.for(e))
      end
    end

    private

    # Deleting the list destroys its attendances: each one gives its session back,
    # as Attendances::Remover does for a single attendance. Returns how many were given back.
    def refund_sessions!(attendance_list)
      attendance_list.attendances.includes(contribution: :contribution_formula).count do |attendance|
        contribution = attendance.contribution
        next false unless contribution&.has_session_limit?

        contribution.refund_session!
        true
      end
    end
  end
end
