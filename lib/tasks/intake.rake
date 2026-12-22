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
    puts "Copy kept: #{sheet.call.backup}" if ENV["AGAIN"].present?
    extraction = Intake::Extraction.new(scans_dir: args[:scans_dir] || Intake.data_dir.join("scans"), sheet: sheet.call, limit:, again: ENV["AGAIN"].present?)
    result = extraction.call { |position, total, error| puts "#{position}/#{total} #{error ? "failed: #{error}" : 'read'}" }
    puts "#{result.read} read, #{result.failed} failed, #{result.remaining} left to read."
    puts "#{result.unsupported} files are neither PDF, PNG nor JPEG and were left out." if result.unsupported.positive?
  rescue Intake::OllamaClient::Unavailable, ArgumentError => e
    abort e.message
  end

  desc "Read again the forms that a person corrected and count the differences by field (changes nothing; LIMIT=n)"
  task :measure, [ :scans_dir ] => :environment do |_task, args|
    Intake::Scans.allow_pdf!
    limit = Integer(ENV["LIMIT"]) if ENV["LIMIT"].present?
    measure = Intake::Measure.new(scans_dir: args[:scans_dir] || Intake.data_dir.join("scans"), forms: existing_forms.call, limit:)
    abort "No form was saved in the review page yet." if measure.forms.empty?

    lines = measure.call { |position| print "\r#{position}/#{measure.forms.size}" }
    puts "\n#{'field'.ljust(20)}right  differs, reported  differs, not reported  reported for nothing"
    lines.each { |field, line| puts "#{field.ljust(20)}#{line.right.to_s.rjust(5)}#{line.reported.to_s.rjust(19)}#{line.missed.to_s.rjust(23)}#{line.needless.to_s.rjust(22)}" }
  rescue Intake::OllamaClient::Unavailable, ArgumentError => e
    abort e.message
  end

  # Prints page names, printed answers and numbers only.
  desc "Compare what is ringed or ticked on the forms a person corrected with the ink measured (no AI, changes nothing)"
  task :ink, [ :scans_dir ] => :environment do |_task, args|
    Intake::Scans.allow_pdf!
    check = Intake::InkCheck.new(scans_dir: args[:scans_dir] || Intake.data_dir.join("scans"), forms: existing_forms.call)
    abort "No form was saved in the review page yet." if check.looked_at.zero?

    result = check.call { |position| print "\r#{position}/#{check.looked_at}" }
    puts "\n#{result.not_printed.size} pages without the printed form found: #{result.not_printed.join(', ')}" if result.not_printed.any?
    puts "\n#{result.gaps.size} differences (page | field | validated | read from the ink | ink measured):"
    result.gaps.each { |gap| puts [ gap.page, gap.field, gap.validated || "-", gap.read || "-", gap.ink.inspect ].join(" | ") }
    puts "\nInk in the boxes (a tick is counted above #{Intake::PrintedForm::TICKED}):"
    result.box_levels.each { |field, levels| levels.each { |answer, inks| puts "#{field} #{answer.presence || '-'}: #{inks.sort.join(' ')}" } }
  end

  desc "Fill in why the rate is reduced on the forms already read, from the boxes ticked (changes no other field)"
  task :reasons, [ :scans_dir ] => :environment do |_task, args|
    Intake::Scans.allow_pdf!
    pages = Intake::Scans.new(args[:scans_dir] || Intake.data_dir.join("scans")).pages.index_by(&:name)
    wanted = existing_forms.call.select { |form| form["reduced_rate_reason"].nil? && pages.key?(form["source_file"]) }.pluck("source_file")
    found = wanted.index_with { |name| Array(Intake::PrintedForm.new(pages[name].read).reduced_rate_reasons) }
    puts "Copy kept: #{sheet.call.backup}"
    sheet.call.update do |forms|
      forms.each { |form| form["reduced_rate_reason"] ||= found[form["source_file"]].first if found[form["source_file"]]&.one? }
    end
    puts "#{found.values.count(&:one?)} reasons filled in, #{found.values.count(&:many?)} forms with several boxes ticked, #{wanted.size} forms looked at."
  end

  desc "Check intake.csv against itself, adherents.csv and the prices, and write status and issues in it"
  task check: :environment do
    members = Intake::MembersFile.new
    result = nil
    book = addresses.call
    book&.prepare(existing_forms.call)
    puts "The addresses were not all compared: #{book.error}" if book&.error
    sheet.call.update { |forms| result = quietly.call { Intake::Checker.new(forms, members:, addresses: book, people: Intake::KnownPeople.new(Intake.data_dir)).call } }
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
    sheet.call.backup
    puts "Comparing the addresses with the national address base..."
    book = addresses.call
    app = Intake::ReviewApp.new(sheet: sheet.call, scans:, export_path: Intake.data_dir.join("a_importer.csv"), addresses: book,
                                people: Intake::KnownPeople.new(Intake.data_dir))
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
