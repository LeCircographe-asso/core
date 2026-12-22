# frozen_string_literal: true

module Ops
  # Turns a copy of the real database into a development database: every personal value is
  # replaced or deleted, the structure and the numbers (memberships, payments, attendances) stay.
  # Run by bin/refresh-dev through `anonymize:all`, on a copy only, never on a live database.
  #
  # Plain SQL on the given connection: no model, no callback, no email, and a copy whose schema is
  # a little older still works (missing tables and columns are skipped). Replacement values come
  # from the row id, so the same record gets the same fake name at every refresh.
  #
  # RULES classifies every text or JSON column of the schema. The spec fails when a column is added
  # without being classified here.
  class Anonymizer
    EMAIL_DOMAIN = "example.test"
    DEV_PASSWORD = "circographe-dev"
    FIRST_NAMES = %w[Alix Bao Camille Dara Eli Farah Gaby Hana Ilan Jade Kim Lou Malo Noor Oriane Paco Rémi Sacha Tess Yael].freeze
    LAST_NAMES = %w[Abricot Bambou Cactus Dahlia Erable Fougere Genet Houx Iris Jasmin Kiwi Lilas Mimosa Noyer Olivier Pivoine
                    Quetsche Roseau Sureau Tilleul].freeze

    # Present values only: an empty column stays empty, so the screens keep their real mix.
    def self.when_present(column, sql) = "CASE WHEN #{column} IS NULL OR #{column} = '' THEN #{column} ELSE #{sql} END"

    def self.pick(list, sql) = "CASE #{sql} % #{list.size} #{list.each_with_index.map { |value, index| "WHEN #{index} THEN '#{value}'" }.join(' ')} END"

    def self.email(prefix, id_sql) = "'#{prefix}' || #{id_sql} || '@#{EMAIL_DOMAIN}'"

    DELETE = :delete
    PUBLIC = :public # content shown on the site or catalogue: kept as it is

    RULES = {
      "people" => {
        scrub: {
          "first_name" => pick(FIRST_NAMES, "id"),
          "last_name" => pick(LAST_NAMES, "(id / #{FIRST_NAMES.size})"),
          "email" => when_present("email", email("membre", "id")),
          "phone" => when_present("phone", "'06' || printf('%08d', id)"),
          "address" => when_present("address", "'1 rue de l''Exemple'"),
          "emergency_contact_name" => when_present("emergency_contact_name", "'Contact Urgence'"),
          "emergency_contact_phone" => when_present("emergency_contact_phone", "'0700000000'"),
          "reduced_rate_proof" => when_present("reduced_rate_proof", "'Justificatif'"),
          "notes" => "NULL", "occupation" => "NULL", "newsletter_unsubscribe_token" => "NULL",
          "birth_date" => "date(birth_date, 'start of month')"
        },
        keep: %w[country member_number reduced_rate_reason specialty town zip_code]
      },
      "users" => {
        scrub: {
          "email_address" => email("membre", "person_id"),
          "password_digest" => :dev_password_digest,
          "email_change_code_digest" => "NULL", "password_reset_token" => "NULL", "password_salt" => "NULL",
          "pending_email_address" => "NULL", "provider" => "NULL", "uid" => "NULL"
        }
      },
      "newsletter_subscribers" => {
        scrub: {
          # The person's address for their first subscriber, so that the record and the newsletter still match.
          "email" => "CASE WHEN person_id IS NOT NULL AND id = (SELECT MIN(other.id) FROM newsletter_subscribers other " \
                     "WHERE other.person_id = newsletter_subscribers.person_id) " \
                     "THEN #{email('membre', 'person_id')} ELSE #{email('abonne', 'id')} END",
          "unsubscribe_token" => "lower(hex(randomblob(24)))",
          "notes" => "NULL"
        },
        keep: %w[source]
      },
      "contact_messages" => {
        scrub: { "name" => "'Contact ' || id", "email" => email("contact", "id"), "body" => "'Message de test.'" },
        keep: %w[category]
      },
      "room_bookings" => {
        scrub: {
          "contact_name" => "'Compagnie ' || id", "contact_email" => email("compagnie", "id"), "project_name" => "'Projet ' || id",
          "description" => when_present("description", "'Description de test.'"),
          "technical_needs" => when_present("technical_needs", "'Besoins techniques de test.'"),
          "internal_notes" => "NULL", "requester_notified_note" => "NULL"
        },
        keep: %w[requester_notified_status]
      },
      "donation_receipts" => {
        scrub: { "donor_name" => "'Donateur ' || id", "donor_address" => when_present("donor_address", "'1 rue de l''Exemple'") },
        keep: %w[issuer issuer_address number]
      },
      "payments" => {
        scrub: { "notes" => "NULL", "offer_reason" => when_present("offer_reason", "'Offert'") },
        keep: %w[original_person_identifier uuid]
      },
      "member_number_histories" => { scrub: { "notes" => "NULL" }, keep: %w[member_number membership_type] },
      "contributions" => { scrub: { "suspended_reason" => when_present("suspended_reason", "'Suspendue'") } },
      "notepads" => { scrub: { "body" => "''" } },
      # Free text, raw CSV lines, addresses in payloads, browser details.
      "sessions" => DELETE, "journal_entries" => DELETE, "payment_audit_logs" => DELETE,
      "bug_reports" => DELETE, "import_rows" => DELETE, "import_runs" => DELETE,
      "action_text_rich_texts" => PUBLIC, "active_storage_attachments" => PUBLIC, "active_storage_blobs" => PUBLIC,
      "active_storage_variant_records" => PUBLIC, "attendance_lists" => PUBLIC, "blogs" => PUBLIC, "board_members" => PUBLIC,
      "contribution_formulas" => PUBLIC, "events" => PUBLIC, "exceptional_closures" => PUBLIC, "faqs" => PUBLIC,
      "feature_flag_changes" => PUBLIC, "gallery_albums" => PUBLIC, "gallery_photos" => PUBLIC, "group_offers" => PUBLIC,
      "membership_categories" => PUBLIC, "membership_types" => PUBLIC, "milestones" => PUBLIC, "partners" => PUBLIC,
      "payment_lines" => PUBLIC, "price_change_logs" => PUBLIC, "rates" => PUBLIC, "site_settings" => PUBLIC, "tags" => PUBLIC
    }.freeze

    # Files attached to deleted rows: the rows go, and so do their blobs (the files are never copied).
    DELETED_ATTACHMENT_OWNERS = "'BugReport', 'ImportRun'"
    EMAIL_COLUMNS = { "people" => "email", "users" => "email_address", "newsletter_subscribers" => "email",
                      "contact_messages" => "email", "room_bookings" => "contact_email" }.freeze
    LIVE_DATABASES = %w[staging.sqlite3 production.sqlite3].freeze

    # Why this file must not be anonymized, or nil. A copy outside the app's storage only.
    def self.refusal(path, env: Rails.env, confirm: ENV["CONFIRM"])
      return "only in development (here: #{env})" unless env.to_s == "development"
      return "give the copy to anonymize: ANONYMIZE_DATABASE=/path/to/copy.sqlite3" if path.blank?

      file = Pathname(path).expand_path
      return "#{file} does not exist" unless file.file?
      return "#{file.basename} is the name of a live database" if LIVE_DATABASES.include?(file.basename.to_s)
      return "#{file} is in the app's storage: work on a copy outside it" if file.to_s.start_with?(Rails.root.join("storage").to_s + "/")
      return "set CONFIRM=anonymize" unless confirm == "anonymize"

      nil
    end

    def initialize(connection)
      @connection = connection
    end

    # Returns { table => rows changed or deleted }.
    def call
      counts = {}
      connection.transaction do
        delete_attachments
        RULES.each do |table, rule|
          next unless connection.table_exists?(table)

          counts[table] = rule == DELETE ? connection.delete("DELETE FROM #{connection.quote_table_name(table)}") : scrub(table, rule) unless rule == PUBLIC
        end
      end
      counts
    end

    # What is still personal after #call: empty when the copy can be used.
    def leaks
      emails = EMAIL_COLUMNS.filter_map do |table, column|
        next unless connection.table_exists?(table) && connection.column_exists?(table, column)

        name = connection.quote_column_name(column)
        count = connection.select_value("SELECT COUNT(*) FROM #{connection.quote_table_name(table)} " \
                                        "WHERE #{name} IS NOT NULL AND #{name} != '' AND #{name} NOT LIKE '%@#{EMAIL_DOMAIN}'")
        "#{table}.#{column}: #{count} real address(es)" if count.positive?
      end
      leftovers = RULES.select { |_table, rule| rule == DELETE }.keys.filter_map do |table|
        next unless connection.table_exists?(table)

        count = connection.select_value("SELECT COUNT(*) FROM #{connection.quote_table_name(table)}")
        "#{table}: #{count} row(s) left" if count.positive?
      end
      emails + leftovers
    end

    private

    attr_reader :connection

    def scrub(table, rule)
      assignments = rule.fetch(:scrub).filter_map do |column, sql|
        "#{column} = #{sql == :dev_password_digest ? connection.quote(dev_password_digest) : sql}" if connection.column_exists?(table, column)
      end
      assignments.any? ? connection.update("UPDATE #{table} SET #{assignments.join(', ')}") : 0
    end

    def dev_password_digest
      @dev_password_digest ||= BCrypt::Password.create(DEV_PASSWORD, cost: BCrypt::Engine::MIN_COST)
    end

    def delete_attachments
      return unless connection.table_exists?("active_storage_attachments")

      connection.delete("DELETE FROM active_storage_attachments WHERE record_type IN (#{DELETED_ATTACHMENT_OWNERS})")
      orphans = "SELECT id FROM active_storage_blobs WHERE id NOT IN (SELECT blob_id FROM active_storage_attachments)"
      connection.delete("DELETE FROM active_storage_variant_records WHERE blob_id IN (#{orphans})") if connection.table_exists?("active_storage_variant_records")
      connection.delete("DELETE FROM active_storage_blobs WHERE id IN (#{orphans})")
    end
  end
end
