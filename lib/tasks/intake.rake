# frozen_string_literal: true

# Paper membership forms (docs/operations/paper_forms_import.md). Files stay in INTAKE_DIR (~/intake-data).
# These tasks print counts and member numbers only, never what a form says: the details are in the CSV files.
namespace :intake do
  sheet = -> { Intake::Sheet.new(Intake.data_dir.join("intake.csv")) }
  # Without this, log/development.log would keep names and addresses in its SQL lines.
  quietly = ->(&block) { Rails.logger.silence(Logger::WARN, &block) }
  existing_forms = lambda do
    sheet.call.forms.presence || abort("No form in #{Intake.data_dir.join('intake.csv')}: run intake:extract first.")
  end

  # LIMIT=10 bin/rails "intake:extract[~/intake-data/scans]"
  desc "Read the scanned forms with the local AI into intake.csv (LIMIT=n for a first try; starts again where it stopped)"
  task :extract, [ :scans_dir ] => :environment do |_task, args|
    limit = Integer(ENV["LIMIT"]) if ENV["LIMIT"].present?
    extraction = Intake::Extraction.new(scans_dir: args[:scans_dir] || Intake.data_dir.join("scans"), sheet: sheet.call, limit:)
    result = extraction.call { |position, total, error| puts "#{position}/#{total} #{error ? "failed: #{error}" : 'read'}" }
    puts "#{result.read} read, #{result.failed} failed, #{result.remaining} left to read."
    puts "#{result.unsupported} files are not PNG or JPEG images and were left out." if result.unsupported.positive?
  rescue Intake::OllamaClient::Unavailable, ArgumentError => e
    abort e.message
  end

  desc "Check intake.csv (numbers, dates, prices, people already known) and write status and issues in it"
  task check: :environment do
    forms = existing_forms.call
    result = quietly.call { Intake::Checker.new(forms).call }
    sheet.call.write(forms)
    puts %w[ok warn error].map { |status| "#{status}: #{result.counts.fetch(status, 0)}" }.join(", ")
    puts "No form for: #{result.missing_numbers.join(', ')}" if result.missing_numbers.any?
  end

  desc "Import the forms that are ok or reviewed=1 (DRY_RUN=1 writes nothing in the database)"
  task import: :environment do
    dry_run = ActiveModel::Type::Boolean.new.cast(ENV["DRY_RUN"].presence) || false
    results = quietly.call { Intake::Importer.new(existing_forms.call, dry_run:).call }
    report = Intake.data_dir.join("intake_report.csv")
    Intake::Sheet.new(report, columns: Intake::Importer::REPORT_COLUMNS).write(results)
    results.group_by { |result| result["result"] }.each do |result, lines|
      puts "#{result}: #{lines.size}#{" (#{lines.filter_map { |line| line['number'] }.join(', ')})" if result.in?(%w[conflict error])}"
    end
    puts dry_run ? "Dry run: nothing was saved. Details in #{report}" : "Details in #{report}"
  end
end
