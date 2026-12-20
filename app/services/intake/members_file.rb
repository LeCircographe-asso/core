# frozen_string_literal: true

module Intake
  # The members' spreadsheet as it stands, exported to CSV. Read only, with the reader of the members' import.
  class MembersFile
    def initialize(path = Intake.data_dir.join("adherents.csv"))
      @path = Pathname(path)
    end

    delegate :exist?, to: :path

    # Lines with someone in them: a number kept in advance, without a name, is not a member.
    def rows = @rows ||= lines.reject(&:empty?)

    def row(number) = by_number[number]

    def directory = @directory ||= Directory.new(rows.index_with(&:itself).compare_by_identity)

    # "N°", first column of the spreadsheet, also on the lines kept in advance.
    def line_index(number)
      @line_indexes ||= lines.to_h { |line| [ line.member_number, line.data["row_index"] ] }
      @line_indexes[number]
    end

    private

    attr_reader :path

    def lines
      @lines ||= exist? ? Imports::MemberRow.parse(path.binread).map { |line| Imports::MemberRow.from_csv(line) } : []
    end

    def by_number = @by_number ||= rows.select(&:member_number).index_by(&:member_number)
  end
end
