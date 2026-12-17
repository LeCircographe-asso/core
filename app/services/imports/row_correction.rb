# frozen_string_literal: true

module Imports
  # Ligne refusée corrigée depuis le rapport : on remplace sa donnée puis on la réimporte comme au premier
  # passage (mêmes contrôles). Elle reste à traiter si le problème demeure, avec le nouveau message.
  class RowCorrection
    Result = Struct.new(:success?, :message, keyword_init: true)

    def initialize(row:, data:, by:)
      @row = row
      @data = data.to_h.transform_values { |value| value.to_s.strip.presence }
      @by = by
    end

    def call
      member_row = MemberRow.new(row.data.merge(data))
      status, message, person_ids, person = MemberRowImporter.new(row: member_row, recorded_by: by).import!
      done = !status.to_s.in?(ImportRow::REJECTED)
      row.update!(data: member_row.data, status: status, message: message, conflicting_person_ids: person_ids, person: person,
                  resolved_by_user: (by if done), resolved_at: (Time.current if done))
      ActiveSupport::Notifications.instrument("import.row_corrected", import_run_id: row.import_run_id, line: row.line_number,
                                                                      status: row.status, person_id: person&.id, actor_id: by.id)
      return Result.new(success?: false, message: I18n.t("imports.corrections.still_rejected", message: message)) unless done

      Result.new(success?: true, message: I18n.t("imports.corrections.done", line: row.line_number,
                                                                             status: I18n.t("admin.import_runs.row_statuses.#{row.status}")))
    end

    private

    attr_reader :row, :data, :by
  end
end
