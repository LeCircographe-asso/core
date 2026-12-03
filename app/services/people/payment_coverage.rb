# frozen_string_literal: true

module People
  # What a payment bought (memberships and contributions). Cancelling the payment stops what is still
  # active, and gives back what an upgrade had replaced; restoring it undoes exactly that, nothing else.
  # Both methods must run inside the transaction that changes the payment.
  class PaymentCoverage
    AUDIT_ACTION = "coverage_stopped"

    def initialize(payment)
      @payment = payment
    end

    def stop!(actor:)
      stopped = active_items.map do |item|
        item.update!(status: :inactive)
        entry_for(item)
      end
      given_back = stopped.filter_map { |entry| give_back(entry) }

      PaymentAuditLog.log(@payment, actor, AUDIT_ACTION, { items: stopped, given_back: given_back })
    end

    def resume!
      last_given_back.each { |entry| stop_again(entry) }

      last_entries("items").filter_map { |entry| find_item(entry) }.each do |item|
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

    def entry_for(item)
      { "type" => item.class.name, "id" => item.id }
    end

    # Reactivates what the stopped item had replaced, unless it overlaps something still active.
    def give_back(entry)
      previous = replaced_by(entry)
      return unless previous && (previous.is_a?(Contribution) ? previous.suspended? : previous.inactive?)
      return if conflict?(previous)

      given_back = entry_for(previous).merge("status" => previous.status)
      given_back["reason"] = previous.suspended_reason if previous.is_a?(Contribution)
      previous.is_a?(Contribution) ? previous.reactivate! : previous.update!(status: :active)
      given_back
    end

    # An item whose own payment is cancelled is not given back: look at what it had itself replaced.
    def replaced_by(entry)
      id = replaced_id(entry)
      return unless id

      previous = { "type" => entry["type"], "id" => id }
      lines = PaymentLine.where(item_type: entry["type"], item_id: id).joins(:payment)
      return replaced_by(previous) if lines.merge(Payment.cancel).exists?

      find_item(previous)
    end

    def replaced_id(entry)
      payment_ids = PaymentLine.where(item_type: entry["type"], item_id: entry["id"]).select(:payment_id)
      PaymentAuditLog.where(payment_id: payment_ids, action: "create").filter_map do |log|
        JSON.parse(log.change_data.presence || "{}").fetch("lines", [])
            .find { |line| line["item_type"] == entry["type"] && line["item_id"] == entry["id"] }&.dig("replaces_id")
      end.first
    end

    def stop_again(entry)
      item = find_item(entry)
      return unless item&.active?

      item.is_a?(Contribution) ? item.suspend!(reason: entry["reason"]) : item.update!(status: :inactive)
    end

    def last_given_back
      last_entries("given_back")
    end

    def last_entries(key)
      log = @payment.payment_audit_logs.where(action: AUDIT_ACTION).order(:id).last
      log ? JSON.parse(log.change_data).fetch(key, []) : []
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
        item.person.contributions.active.usable.where.not(id: item.id).exists?
      end
    end
  end
end
