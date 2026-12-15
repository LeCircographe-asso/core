# frozen_string_literal: true

module People
  # Deletes test records for good, with their payments: the totals and the member numbers are as if they
  # had never existed. Not for a real member (use the archive or a merge): an imported record, a staff
  # account, an issued donation receipt or anything shared with another person is refused.
  #
  # Everything happens in one transaction. Without `confirm`, it is rolled back: the preview runs the
  # real deletion, so it also finds what the database would refuse.
  class Purger < BaseService
    class Refused < StandardError; end

    IMPORTED = %w[created created_without_contact attached renewed].freeze

    attribute :confirm, :boolean, default: false
    attr_accessor :person_ids

    def call
      outcome = nil
      ActiveRecord::Base.transaction do
        outcome = purge
        raise ActiveRecord::Rollback unless confirm
      end
      outcome
    rescue Refused => e
      failure(e.message)
    rescue ActiveRecord::ActiveRecordError => e
      failure(refusal(:database, details: e.message))
    end

    private

    def ids = @ids ||= Array(person_ids).map(&:to_i).uniq

    def people = @people ||= Person.where(id: ids).order(:id).to_a

    def users = @users ||= User.where(person_id: ids).to_a

    def payments = Payment.where(person_id: ids)

    def lines = PaymentLine.where(payment_id: payments.select(:id))

    def purge
      check_people
      check_links_with_others
      summaries = people.map { |person| summarize(person) }

      payments.find_each(&:hard_delete!)
      [ Attendance, Contribution, Membership, MemberNumberHistory, NewsletterSubscriber ].each do |model|
        model.where(person_id: ids).find_each(&:destroy!)
      end
      detached = forget(:users, users.map(&:id), except: %w[sessions event_interests])
      users.each(&:destroy!)
      forget_import_conflicts
      detached.merge!(forget(:people, ids)) { |_column, accounts, records| accounts + records }
      people.each { |person| person.reload.destroy! }

      summaries.each { |summary| ActiveSupport::Notifications.instrument("person.purged", summary.except(:name)) }
      success(people: summaries, detached: detached, confirmed: confirm)
    end

    def check_people
      missing = ids - people.map(&:id)
      refuse(:missing, ids: missing.join(", ")) if ids.empty? || missing.any?
      refuse(:staff) if users.any?(&:has_system_role?)
      refuse(:imported) if ImportRow.exists?(person_id: ids, status: IMPORTED)
      refuse(:receipt) if DonationReceipt.exists?(payment_line_id: lines.select(:id))
    end

    # A payment made for someone else, or by someone else, and a lent pack.
    def check_links_with_others
      others_lines = PaymentLine.where.not(payment_id: payments.select(:id))
      shared = lines.where.not(person_id: ids + [ nil ]).exists? || others_lines.exists?(person_id: ids)
      shared ||= [ Membership, Contribution ].any? do |model|
        model.where(id: items_of(lines, model)).where.not(person_id: ids).exists? ||
          model.where(id: items_of(others_lines, model)).exists?(person_id: ids)
      end
      owned = Contribution.where(person_id: ids).select(:id)
      shared ||= Attendance.where(contribution_id: owned).where.not(person_id: ids).exists?
      shared ||= Attendance.where(person_id: ids).where.not(contribution_id: nil).where.not(contribution_id: owned).exists?
      refuse(:shared) if shared
    end

    def items_of(scope, model) = scope.where(item_type: model.name).select(:item_id)

    # What stays but names the record (message, bug report, "handled by"…) no longer names anyone.
    # Where the database requires a name (who recorded a payment, who ran an import), the purge is refused.
    def forget(table, record_ids, except: [])
      references_to(table).each_with_object({}) do |(model, column), detached|
        next if except.include?(model.table_name)

        rows = model.where(column => record_ids)
        count = rows.count
        next if count.zero?

        name = "#{model.table_name}.#{column}"
        refuse(:required, column: name, count: count) unless model.columns_hash[column].null

        rows.update_all(column => nil) # rubocop:disable Rails/SkipsModelValidations
        detached[name] = count
      end
    end

    def references_to(table)
      connection = ActiveRecord::Base.connection
      connection.tables.flat_map { |name| connection.foreign_keys(name) }
                .select { |key| key.to_table == table.to_s && key.from_table != "users" && key.on_delete.nil? }
                .map { |key| [ key.from_table.classify.constantize, key.column ] }
    end

    def forget_import_conflicts
      ImportRow.find_each do |row|
        next unless row.conflicting_person_ids.intersect?(ids)

        row.update!(conflicting_person_ids: row.conflicting_person_ids - ids)
      end
    end

    def summarize(person)
      {
        purged_person_id: person.id,
        name: person.full_name,
        numbers: ([ person.member_number ] + person.member_number_histories.pluck(:member_number)).compact_blank.uniq,
        payment_ids: person.payments.order(:id).ids,
        total_cents: person.payments.sum(:total_cents),
        memberships: person.memberships.count,
        contributions: person.contributions.count,
        attendances: person.attendances.count,
        account: person.user.present?
      }
    end

    def refuse(key, **details) = raise(Refused, refusal(key, **details))

    def refusal(key, **details) = I18n.t("services.person_purger.#{key}", **details)
  end
end
