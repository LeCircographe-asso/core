# frozen_string_literal: true

require "csv"

module Imports
  # Traite un ImportRun (lot 1, S1–S3) : chaque ligne du fichier devient une ImportRow avec son résultat.
  # Rien n'est jamais résolu automatiquement : un conflit attend l'arbitrage de l'admin (ConflictResolution).
  class MemberImportService
    PROGRESS_EVERY = 10

    def initialize(import_run:)
      @run = import_run
    end

    def call
      run.update!(status: :running, started_at: Time.current)
      rows = parse(run.file.download)
      run.update!(total_rows: rows.size)

      rows.each_with_index do |csv_row, index|
        import(MemberRow.from_csv(csv_row), index + 2) # ligne 1 = en-tête
        run.update!(processed_rows: index + 1) if ((index + 1) % PROGRESS_EVERY).zero?
      end

      run.update!(status: :completed, processed_rows: rows.size, finished_at: Time.current, years: years_covered)
      ActiveSupport::Notifications.instrument("import.completed", import_run_id: run.id, filename: run.filename,
                                                                  rows: rows.size, actor_id: run.user_id)
    rescue CSV::MalformedCSVError => e
      run.update!(status: :failed, error_message: e.message, finished_at: Time.current)
    rescue StandardError => e
      # Le rapport ne doit jamais rester « en cours » : on marque l'échec puis on laisse le job le signaler.
      run.update!(status: :failed, error_message: e.message, finished_at: Time.current)
      raise
    end

    private

    attr_reader :run

    # Google Sheets exporte parfois en tabulations et avec un BOM.
    def parse(content)
      text = content.dup.force_encoding("UTF-8").delete_prefix("﻿")
      separator = text.lines.first.to_s.include?("\t") ? "\t" : ","
      CSV.parse(text, headers: true, col_sep: separator, liberal_parsing: true)
    end

    def import(row, line_number)
      importer = MemberRowImporter.new(row: row, recorded_by: run.user)
      status, message, person_ids = importer.classify
      person =
        case status
        when nil then importer.create_person!
        when :renewal then importer.renew!(Person.find(person_ids.first))
        end
      status = { nil => :created, renewal: :renewed }.fetch(status, status)
      message ||= I18n.t("imports.rows.renewed", year: row.number_year) if status == :renewed
      store(line_number, row, status, message, person_ids, person)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, MemberRowImporter::Error => e
      store(line_number, row, :error, e.message, [], nil)
    end

    # H5 : années des numéros présents dans le fichier (25C… → 2025).
    def years_covered
      run.import_rows.filter_map { |import_row| MemberRow.new(import_row.data).number_year }.uniq.sort
    end

    def store(line_number, row, status, message, person_ids, person)
      run.import_rows.create!(line_number: line_number, status: status, message: message, data: row.data,
                              conflicting_person_ids: Array(person_ids), person: person)
    end
  end
end
