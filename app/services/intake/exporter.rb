# frozen_string_literal: true

module Intake
  # Writes the forms that are ready as lines of the members' spreadsheet: same columns, same order, only the
  # members it does not have yet. To import from the admin, or to paste in the spreadsheet.
  class Exporter
    HEADERS = Imports::MemberRow::SHEET_HEADERS.freeze

    def initialize(forms, path:, members: MembersFile.new)
      @forms = forms
      @sheet = Sheet.new(path, columns: HEADERS.values, separator: ",")
      @members = members
    end

    # => the forms written, in the order of their numbers.
    def call
      ready = forms.select(&:ready?).sort_by { |form| form.parsed_number[:number] }
      sheet.write(ready.map { |form| line(form.member_row) })
      ready
    end

    private

    attr_reader :forms, :sheet, :members

    def line(row)
      values = row.data.merge(
        "row_index" => members.line_index(row.member_number),
        "birth_date" => french(row.birth_date) || row.data["birth_date"],
        "payment_date" => french(Imports::MemberRow.parse_date(row.data["payment_date"])) || row.data["payment_date"]
      )
      HEADERS.to_h { |key, header| [ header, values[key.to_s] ] }
    end

    def french(date) = date&.strftime("%d/%m/%Y")
  end
end
