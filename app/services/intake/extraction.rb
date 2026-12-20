# frozen_string_literal: true

module Intake
  # Reads the scans of a folder one after the other and adds each to the sheet at once: stopped halfway, it goes
  # on with the scans that are not in the sheet yet.
  class Extraction
    IMAGES = %w[.png .jpg .jpeg].freeze
    Result = Struct.new(:read, :failed, :remaining, :unsupported, keyword_init: true)

    def initialize(scans_dir:, sheet:, extractor: MembershipFormExtractor.new, limit: nil)
      @scans_dir = Pathname(File.expand_path(scans_dir))
      @sheet = sheet
      @extractor = extractor
      @limit = limit
    end

    # Yields (position, total, error or nil) after each scan. Raises OllamaClient::Unavailable when nobody answers.
    def call
      raise ArgumentError, "#{scans_dir} is not a folder" unless scans_dir.directory?

      files = scans_dir.glob("**/*").select(&:file?).map { |path| path.relative_path_from(scans_dir).to_s }.reject { |name| name.start_with?(".") }.sort
      images, unsupported = files.partition { |name| File.extname(name).downcase.in?(IMAGES) }
      todo = images - sheet.forms.pluck("source_file")
      batch = limit ? todo.first(limit) : todo
      failed = batch.each_with_index.count do |name, index|
        error = read(name)
        yield index + 1, batch.size, error if block_given?
        error
      end
      Result.new(read: batch.size - failed, failed:, remaining: todo.size - batch.size + failed, unsupported: unsupported.size)
    end

    private

    attr_reader :scans_dir, :sheet, :extractor, :limit

    def read(name)
      form = Form.new(extractor.call(scans_dir.join(name)).merge("source_file" => name))
      # Read again each time: the sheet may have been corrected meanwhile.
      sheet.write(sheet.forms << form)
      nil
    rescue OllamaClient::Unavailable
      raise
    rescue OllamaClient::Error => e
      e.message
    end
  end
end
