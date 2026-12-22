# frozen_string_literal: true

require "ostruct"

module People
  class PaymentUpdater
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :payment, :errors, :message, keyword_init: true)

    attr_accessor :payment

    attribute :payment_id, :integer
    attribute :total_cents, :integer
    attribute :payment_method, :string
    attribute :status, :string
    attribute :notes, :string
    attribute :offer_reason, :string
    attribute :updated_by_id, :integer

    validates :updated_by_id, presence: true
    validate :payment_identifier_present
    validates :total_cents, numericality: { greater_than: 0 }, allow_nil: true
    validates :payment_method, inclusion: { in: Payment.payment_methods.keys }, allow_nil: true
    validates :status, inclusion: { in: %w[pending success cancel] }, allow_nil: true
    validate :offer_reason_required_for_offered_update

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      target_payment = resolve_payment
      updater = resolve_updater

      return failure(I18n.t("services.errors.insufficient_permissions.generic")) unless updater.can?("payments.correct")

      update_attrs = build_update_attributes

      ActiveRecord::Base.transaction do
        # Reads the latest status under the write lock: a colleague may have just changed it.
        target_payment.reload
        problem = cancellation_message(target_payment) || total_cents_mismatch_message(target_payment, update_attrs) ||
                  creation_rule_message(target_payment, update_attrs)
        return failure(problem) if problem

        if update_attrs.any?
          target_payment.audit_actor = updater
          target_payment.update!(update_attrs)
          log_changes(target_payment, updater)
        end

        ActiveSupport::Notifications.instrument(
          "payment.updated",
          payment_id: target_payment.id,
          person_id: target_payment.person_id,
          updated_by_id: updater.id,
          changes: target_payment.previous_changes
        )

        success(payment: target_payment, message: "Payment updated successfully")
      end
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::PaymentUpdater] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    private

    def resolve_payment
      return payment if payment.present?

      Payment.find(payment_id)
    end

    def resolve_updater
      User.find(updated_by_id)
    end

    def build_update_attributes
      {}.tap do |attrs|
        attrs[:total_cents] = total_cents if total_cents.present?
        attrs[:payment_method] = payment_method if payment_method.present?
        attrs[:status] = status if status.present?
        attrs[:notes] = notes.presence unless notes.nil?
        attrs[:offer_reason] = normalized_offer_reason if should_update_offer_reason?
        attrs[:offer_reason] = nil if clears_offer_reason?
      end
    end

    def total_cents_mismatch_message(target_payment, update_attrs)
      return nil unless update_attrs.key?(:total_cents)

      return nil if target_payment.payment_lines.none?

      lines_sum = target_payment.payment_lines.sum(:amount_cents)
      return nil if update_attrs[:total_cents].to_i == lines_sum

      I18n.t("services.errors.payment_total_mismatch", lines: euros(lines_sum), total: euros(update_attrs[:total_cents]))
    end

    # The rules a payment met when it was recorded (People::PaymentRecorder, FrontDesk::Checkout)
    # still hold after a correction.
    def creation_rule_message(target_payment, update_attrs)
      method = (update_attrs[:payment_method] || target_payment.payment_method).to_s
      total = (update_attrs[:total_cents] || target_payment.total_cents).to_i

      if method == "offered"
        I18n.t("services.errors.offered_with_donation") if target_payment.payment_lines.donations.exists?
      elsif !total.positive?
        I18n.t("services.errors.paid_total_must_be_positive")
      end
    end

    def euros(cents)
      Priceable.format_euros(cents, decimals: true)
    end

    # Cancelling and restoring also stop or give back what was bought: each has its own service.
    def cancellation_message(target_payment)
      return if status.blank? || status == target_payment.status
      return unless [ status, target_payment.status ].include?("cancel")

      I18n.t("services.errors.use_cancel_or_restore")
    end

    def log_changes(target_payment, updater)
      changes = target_payment.saved_changes.except("updated_at", "status")
      return if changes.empty?

      PaymentAuditLog.log(target_payment, updater, "update", changes)
    end

    def payment_identifier_present
      errors.add(:payment_id, :blank) if payment.blank? && payment_id.blank?
    end

    def normalized_offer_reason
      offer_reason.to_s.strip.presence
    end

    def should_update_offer_reason?
      offer_reason.present? || payment_method == "offered"
    end

    def clears_offer_reason?
      payment_method.present? && payment_method != "offered"
    end

    def resulting_payment_method
      payment_method.presence || resolve_payment.payment_method
    end

    def offer_reason_required_for_offered_update
      return unless resulting_payment_method == "offered"
      return if normalized_offer_reason.present? || resolve_payment.offer_reason.present?

      errors.add(:offer_reason, :blank)
    rescue ActiveRecord::RecordNotFound
      nil
    end

    def success(payment:, message:)
      Result.new(success?: true, payment: payment, errors: [], message: message)
    end

    def failure(message, errors = nil)
      Result.new(success?: false, payment: nil, errors: Array(errors || message), message: message)
    end
  end
end
