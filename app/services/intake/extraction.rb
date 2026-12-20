# frozen_string_literal: true

module Intake
  # Reads the scans of a folder one after the other and adds each to the sheet at once: stopped halfway, it goes
  # on with the pages that are not in the sheet yet.
  class Extraction
    Result = Struct.new(:read, :failed, :remaining, :unsupported, keyword_init: true)

    def initialize(scans_dir:, sheet:, extractor: MembershipFormExtractor.new, limit: nil)
      @scans = Scans.new(scans_dir)
      @sheet = sheet
      @extractor = extractor
      @limit = limit
    end

    # Yields (position, total, error or nil) after each page. Raises OllamaClient::Unavailable when nobody answers.
    def call
      done = sheet.forms.pluck("source_file")
      todo = scans.pages.reject { |page| page.name.in?(done) }
      batch = limit ? todo.first(limit) : todo
      failed = batch.each_with_index.count do |page, index|
        error = read(page)
        yield index + 1, batch.size, error if block_given?
        error
      end
      Result.new(read: batch.size - failed, failed:, remaining: todo.size - batch.size + failed, unsupported: scans.unsupported.size)
    end

    private

    attr_reader :scans, :sheet, :extractor, :limit

    def read(page)
      form = Form.new(extractor.call(page.read).merge("source_file" => page.name))
      # Read again each time: the sheet may have been corrected meanwhile.
      sheet.write(sheet.forms << form)
      nil
    rescue OllamaClient::Unavailable
      raise
    rescue OllamaClient::Error, Scans::Error => e
      e.message
    end
  end
end
