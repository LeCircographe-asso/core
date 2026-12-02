# frozen_string_literal: true

require "csv"

module Imports
  # Lignes à reprendre dans le Google Sheet (erreurs et conflits non arbitrés), dans l'ordre des colonnes du
  # fichier d'origine, précédées du numéro de ligne et du motif.
  class RejectedRowsCsv
    def initialize(import_run)
      @run = import_run
    end

    def to_csv
      CSV.generate do |csv|
        csv << [ "Ligne", "Motif", *MemberRow::COLUMNS.keys ]
        @run.import_rows.rejected.each do |row|
          csv << [ row.line_number, row.message, *MemberRow::COLUMNS.keys.map { |key| sanitize(row.data[key.to_s]) } ]
        end
      end
    end

    private

    # Évite l'injection de formules à l'ouverture dans un tableur.
    def sanitize(value)
      value.to_s.start_with?("=", "+", "-", "@") ? "'#{value}" : value
    end
  end
end
