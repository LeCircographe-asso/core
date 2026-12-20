# frozen_string_literal: true

require "csv"

module Intake
  # The CSV file between two steps, corrected by hand in a spreadsheet in the meantime. Written for a French
  # Excel (";" and BOM), read back whatever the spreadsheet made of it.
  class Sheet
    Error = Class.new(StandardError)
    BOM = "\uFEFF"
    FORMULA = /\A[=+\-@]/

    def initialize(path, columns: Form::COLUMNS, separator: ";")
      @path = Pathname(path)
      @separator = separator
      @columns = columns
    end

    def forms
      return [] unless path.exist?

      content = text
      table = CSV.parse(content, headers: true, col_sep: separator_of(content))
      missing = columns - table.headers.compact.map(&:strip)
      raise Error, "#{path.basename}: missing columns #{missing.join(', ')}" if missing.any?

      table.reject { |row| row.fields.all?(&:blank?) }.map do |row|
        Form.new(row.to_h.compact.to_h { |header, cell| [ header.strip, cell.to_s.sub(Imports::MemberRow::EXPORT_FORMULA_GUARD, "") ] })
      end
    end

    # Changes the forms under a lock: the reading of the scans and a correction may happen at the same time.
    def update
      path.dirname.mkpath
      File.open(path.sub_ext(".lock"), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        current = forms
        yield current
        write(current)
        current
      end
    end

    # Through a temporary file: a crash never leaves half a sheet. Readable by its owner only.
    def write(rows)
      content = CSV.generate(BOM.dup, col_sep: separator) do |csv|
        csv << columns
        rows.each { |row| csv << columns.map { |column| guard(row[column]) } }
      end
      path.dirname.mkpath
      temporary = path.sub_ext(".tmp")
      File.open(temporary, "w", 0o600) { |file| file.write(content) }
      temporary.rename(path)
    end

    private

    attr_reader :path, :columns, :separator

    def text
      content = path.binread.force_encoding("UTF-8")
      content = content.encode("UTF-8", "Windows-1252", undef: :replace) unless content.valid_encoding?
      content.delete_prefix(BOM)
    end

    def separator_of(content)
      header = content.lines.first.to_s
      [ ";", "\t", "," ].max_by { |candidate| header.count(candidate) }
    end

    # A spreadsheet would run a cell that starts like a formula, and turn "+33…" into a number.
    def guard(value)
      value.to_s.match?(FORMULA) ? "'#{value}" : value
    end
  end
end
