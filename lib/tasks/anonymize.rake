# frozen_string_literal: true

# Run by bin/refresh-dev, on a copy of the real database kept outside the repository:
#
#   CONFIRM=anonymize ANONYMIZE_DATABASE=~/private/circographe-refresh/copy.sqlite3 bin/rails anonymize:all
#   ANONYMIZE_DATABASE=~/private/circographe-refresh/copy.sqlite3 bin/rails anonymize:check
#
# The app's own database is never touched: the task connects to the given file only.
namespace :anonymize do
  connect = lambda do |confirm|
    path = ENV["ANONYMIZE_DATABASE"]
    refusal = Ops::Anonymizer.refusal(path, confirm: confirm)
    abort "anonymize: refused, #{refusal}" if refusal

    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.expand_path(path))
    ActiveRecord::Base.connection
  end

  desc "Replace or delete every personal value in the copy given by ANONYMIZE_DATABASE (needs CONFIRM=anonymize)"
  task all: :environment do
    connection = connect.call(ENV["CONFIRM"])
    counts = Ops::Anonymizer.new(connection).call
    # Outside the transaction: the old values must not stay in free pages or in the write-ahead log.
    connection.execute("PRAGMA journal_mode = DELETE")
    connection.execute("VACUUM")
    counts.each { |table, count| puts format("%-28s %d", table, count) }

    leaks = Ops::Anonymizer.new(connection).leaks
    abort "anonymize: NOT clean\n  #{leaks.join("\n  ")}" if leaks.any?
    puts "anonymize: done. Every account signs in with the password #{Ops::Anonymizer::DEV_PASSWORD.inspect}."
  end

  desc "Check that the copy given by ANONYMIZE_DATABASE holds no real address and no deleted table"
  task check: :environment do
    leaks = Ops::Anonymizer.new(connect.call("anonymize")).leaks
    abort "anonymize: NOT clean\n  #{leaks.join("\n  ")}" if leaks.any?
    puts "anonymize: clean."
  end
end
