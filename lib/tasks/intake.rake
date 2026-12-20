# frozen_string_literal: true

# Paper membership forms (docs/operations/paper_forms_import.md). Files stay in INTAKE_DIR (~/intake-data).
# These tasks print counts and member numbers only, never what a form says: the details are in the CSV files.
namespace :intake do
  sheet = -> { Intake::Sheet.new(Intake.data_dir.join("intake.csv")) }
  # INTAKE_ADDRESSES=off keeps the addresses on this computer too.
  addresses = -> { Intake::AddressBook.new(Intake.data_dir.join("addresses.json")) unless ENV["INTAKE_ADDRESSES"] == "off" }
  # Without this, log/development.log would keep names and addresses in its SQL lines.
  quietly = ->(&block) { Rails.logger.silence(Logger::WARN, &block) }
  existing_forms = lambda do
    sheet.call.forms.presence || abort("No form in #{Intake.data_dir.join('intake.csv')}: run intake:extract first.")
  end

  # LIMIT=10 bin/rails "intake:extract[~/intake-data/scans]"
  desc "Read the scanned forms with the local AI into intake.csv (LIMIT=n for a first try; AGAIN=1 to read once more those nobody corrected)"
  task :extract, [ :scans_dir ] => :environment do |_task, args|
    Intake::Scans.allow_pdf!
    limit = Integer(ENV["LIMIT"]) if ENV["LIMIT"].present?
    extraction = Intake::Extraction.new(scans_dir: args[:scans_dir] || Intake.data_dir.join("scans"), sheet: sheet.call, limit:, again: ENV["AGAIN"].present?)
    result = extraction.call { |position, total, error| puts "#{position}/#{total} #{error ? "failed: #{error}" : 'read'}" }
    puts "#{result.read} read, #{result.failed} failed, #{result.remaining} left to read."
    puts "#{result.unsupported} files are neither PDF, PNG nor JPEG and were left out." if result.unsupported.positive?
  rescue Intake::OllamaClient::Unavailable, ArgumentError => e
    abort e.message
  end

  desc "Check intake.csv against itself, adherents.csv and the prices, and write status and issues in it"
  task check: :environment do
    members = Intake::MembersFile.new
    result = nil
    book = addresses.call
    book&.prepare(existing_forms.call)
    puts "The addresses were not all compared: #{book.error}" if book&.error
    sheet.call.update { |forms| result = quietly.call { Intake::Checker.new(forms, members:, addresses: book).call } }
    puts "adherents.csv is not in #{Intake.data_dir}: the forms were not compared with the members' spreadsheet." unless members.exist?
    puts %w[ok warn error known].map { |status| "#{status}: #{result.counts.fetch(status, 0)}" }.join(", ")
    puts "No form for: #{result.missing_numbers.join(', ')}" if result.missing_numbers.any?
  end

  # On this computer only: nothing else on the network can open it.
  desc "Open the page where a person compares each scan with what was read, on http://localhost:4747"
  task :review, [ :scans_dir ] => :environment do |_task, args|
    require "puma"
    existing_forms.call
    Intake::Scans.allow_pdf!
    Rails.logger.level = Logger::WARN
    scans = Intake::Scans.new(args[:scans_dir] || Intake.data_dir.join("scans"))
    puts "Comparing the addresses with the national address base..."
    book = addresses.call
    app = Intake::ReviewApp.new(sheet: sheet.call, scans:, export_path: Intake.data_dir.join("a_importer.csv"), addresses: book)
    puts "The addresses were not all compared: #{book.error}" if book&.error
    server = Puma::Server.new(app)
    server.add_tcp_listener("127.0.0.1", Intake::ReviewApp::PORT)
    puts "Open http://localhost:#{Intake::ReviewApp::PORT} (Ctrl+C to stop)"
    server.run.join
  rescue Interrupt
    server&.stop(true)
  end

  desc "Check again, then write the forms that are ok, or warn with reviewed=1, to a_importer.csv for the import of the admin"
  task export: :check do
    forms = sheet.call.forms
    path = Intake.data_dir.join("a_importer.csv")
    written = Intake::Exporter.new(forms, path:).call
    puts "#{written.size} of #{forms.size} forms written to #{path}"
  end
end
