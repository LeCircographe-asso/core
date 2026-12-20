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

    def headers = (exist? ? Imports::MemberRow.parse(path.binread).headers : nil)

    # Providers that at least two members have.
    def email_domains = @email_domains ||= rows.filter_map { |row| row.email.to_s.split("@", 2).last }.tally.select { |_domain, count| count > 1 }.keys

    # Those of a town that at least three members share, most frequent first: to spot a misread digit.
    def postal_codes(town)
      @postal_codes ||= rows.group_by { |row| plain(row.town) }.transform_values do |neighbors|
        codes = neighbors.filter_map(&:zip_code).grep(/\A\d{5}\z/).tally
        codes.values.sum >= 3 ? codes.select { |_code, count| count * 10 >= codes.values.sum }.sort_by { |_code, count| -count }.map(&:first) : []
      end
      @postal_codes.fetch(plain(town), [])
    end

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

    def plain(text) = I18n.transliterate(text.to_s).downcase.squish.presence || :none

    def by_number = @by_number ||= rows.select(&:member_number).index_by(&:member_number)
  end
end
