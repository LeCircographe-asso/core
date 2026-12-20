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
    Intake::Scans.allow_pdf!
    limit = Integer(ENV["LIMIT"]) if ENV["LIMIT"].present?
    extraction = Intake::Extraction.new(scans_dir: args[:scans_dir] || Intake.data_dir.join("scans"), sheet: sheet.call, limit:)
    result = extraction.call { |position, total, error| puts "#{position}/#{total} #{error ? "failed: #{error}" : 'read'}" }
    puts "#{result.read} read, #{result.failed} failed, #{result.remaining} left to read."
    puts "#{result.unsupported} files are neither PDF, PNG nor JPEG and were left out." if result.unsupported.positive?
  rescue Intake::OllamaClient::Unavailable, ArgumentError => e
    abort e.message
  end

  desc "Check intake.csv against itself, adherents.csv and the prices, and write status and issues in it"
  task check: :environment do
    forms = existing_forms.call
    members = Intake::MembersFile.new
    result = quietly.call { Intake::Checker.new(forms, members:).call }
    sheet.call.write(forms)
    puts "adherents.csv is not in #{Intake.data_dir}: the forms were not compared with the members' spreadsheet." unless members.exist?
    puts %w[ok warn error known].map { |status| "#{status}: #{result.counts.fetch(status, 0)}" }.join(", ")
    puts "No form for: #{result.missing_numbers.join(', ')}" if result.missing_numbers.any?
  end

  desc "Write the forms that are ok or reviewed=1 to a_importer.csv, for the members' import of the admin"
  task export: :environment do
    forms = existing_forms.call
    path = Intake.data_dir.join("a_importer.csv")
    written = Intake::Exporter.new(forms, path:).call
    puts "#{written.size} of #{forms.size} forms written to #{path}"
  end
end
