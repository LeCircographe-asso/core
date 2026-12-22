# frozen_string_literal: true

module AttendanceLists
  class Creator < BaseService
    attribute :name, :string
    attribute :status, :string
    attribute :list_type, :string
    attribute :start_date, :datetime
    attribute :created_by_id, :integer

    validates :start_date, presence: true
    validates :created_by_id, presence: true

    # `:datetime` d'ActiveModel lit une heure saisie dans le fuseau de la machine (UTC sur le
    # serveur) : on la lit comme la colonne, dans le fuseau de l'application.
    def start_date=(value)
      super(AttendanceList.type_for_attribute("start_date").cast(value))
    end

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      begin
        User.find(created_by_id)

        # Set default start date to current time if not provided
        actual_start_date = start_date || Time.current

        # Set end date to end of the day (le modèle fait déjà cette logique, mais on la garde pour cohérence)
        end_date = actual_start_date.change(hour: 23, min: 59, sec: 59)

        attendance_list = AttendanceList.create!(
          name: name,
          status: status || "open", # Utiliser l'enum par défaut du modèle (open, close, archived)
          list_type: list_type,
          start_date: actual_start_date,
          end_date: end_date,
          event: event_of_the_day(actual_start_date)
        )

        # Instrumentation pour audit
        ActiveSupport::Notifications.instrument(
          "attendance_list.created",
          attendance_list_id: attendance_list.id,
          name: attendance_list.name,
          created_by_id: created_by_id
        )

        success(attendance_list: attendance_list, message: "Liste de présence créée avec succès !")
      rescue ActiveRecord::RecordNotFound => e
        failure(ErrorMessage.for(e))
      rescue ActiveRecord::RecordInvalid => e
        failure(ErrorMessage.for(e))
      rescue StandardError => e
        Rails.logger.error "[AttendanceLists::Creator] Error: #{e.message}"
        failure(ErrorMessage.for(e))
      end
    end

    private

    # A register of type "event" made by hand is the event's register when that day holds exactly
    # one event without one: the event front desk then ticks into it and makes no second register.
    # No event that day, or several: left untied, as before.
    def event_of_the_day(day)
      return unless list_type == "event"

      candidates = Event.on_day(day).where.missing(:attendance_list).limit(2).to_a
      candidates.first if candidates.one?
    end
  end
end
