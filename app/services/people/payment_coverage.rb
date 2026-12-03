# frozen_string_literal: true

module People
  # What a payment bought (memberships and contributions). Cancelling the payment stops what is still
  # active; restoring it gives back exactly what the cancellation stopped, nothing else.
  # Both methods must run inside the transaction that changes the payment.
  class PaymentCoverage
    AUDIT_ACTION = "coverage_stopped"

    def initialize(payment)
      @payment = payment
    end

    def stop!(actor:)
      stopped = active_items.map do |item|
        item.update!(status: :inactive)
        { "type" => item.class.name, "id" => item.id }
      end

      PaymentAuditLog.log(@payment, actor, AUDIT_ACTION, { items: stopped })
    end

    def resume!
      last_stopped_items.each do |item|
        next unless item.inactive?

        raise I18n.t("services.errors.restore_conflict", name: item.person.full_name) if conflict?(item)

        item.update!(status: :active)
      end
    end

    private

    def lines
      @payment.payment_lines.reload.where(item_type: %w[Membership Contribution])
    end

    def active_items
      lines.filter_map(&:item).select(&:active?)
    end

    def last_stopped_items
      log = @payment.payment_audit_logs.where(action: AUDIT_ACTION).order(:id).last
      return [] unless log

      JSON.parse(log.change_data).fetch("items").filter_map { |entry| find_item(entry) }
    end

    def find_item(entry)
      case entry["type"]
      when "Membership" then Membership.find_by(id: entry["id"])
      when "Contribution" then Contribution.find_by(id: entry["id"])
      end
    end

    def conflict?(item)
      case item
      when Membership
        item.person.memberships.active.exists?([ "started_at <= ? AND ended_at >= ?", item.ended_at, item.started_at ])
      when Contribution
        item.person.contributions.active.usable.exists?
      end
    end
  end
end
