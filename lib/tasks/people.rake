# frozen_string_literal: true

namespace :people do
  # Preview:  bin/rails "people:purge[12,34]"
  # For good: CONFIRM=delete bin/rails "people:purge[12,34]"
  desc "Delete test records for good, with their payments (preview only unless CONFIRM=delete)"
  task purge: :environment do |_task, args|
    result = People::Purger.new(person_ids: args.extras, confirm: ENV["CONFIRM"] == "delete").call
    abort "Nothing deleted: #{result.message}" unless result.success?

    result.people.each do |person|
      puts "##{person[:purged_person_id]} #{person[:name]} (#{person[:numbers].join(", ").presence || "no number"})"
      puts "   payments: #{person[:payment_ids].size}, #{format("%.2f", person[:total_cents] / 100.0)} EUR; " \
           "memberships: #{person[:memberships]}; contributions: #{person[:contributions]}; " \
           "attendances: #{person[:attendances]}; account: #{person[:account] ? "yes" : "no"}"
    end
    result.detached.each { |column, count| puts "kept without the name: #{column} (#{count})" }
    puts result.confirmed ? "\nDeleted." : "\nPreview: nothing was deleted. Run again with CONFIRM=delete."
  end
end
