# frozen_string_literal: true

require "ostruct"

module People
  class PaymentRestorer
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :payment, :errors, :message, keyword_init: true)

    attr_accessor :payment

    attribute :payment_id, :integer
    attribute :restored_by_id, :integer
    attribute :reason, :string

    validates :restored_by_id, presence: true
    validates :reason, presence: true
    validate :payment_identifier_present

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      target_payment = resolve_payment
      restorer = resolve_restorer

      return failure(I18n.t("services.errors.insufficient_permissions.generic")) unless restorer.can?("payments.correct")

      ActiveRecord::Base.transaction do
        # Reads the latest status under the write lock: a colleague may have just changed it.
        target_payment.reload
        return failure(I18n.t("services.errors.payment_not_cancelled")) unless target_payment.status == "cancel"

        target_payment.audit_actor = restorer
        People::PaymentCoverage.new(target_payment).resume!
        target_payment.update!(status: status_before_cancellation(target_payment), notes: append_note(target_payment.notes, "Restored: #{reason}"))

        ActiveSupport::Notifications.instrument(
          "payment.restored",
          payment_id: target_payment.id,
          person_id: target_payment.person_id,
          restored_by_id: restorer.id,
          reason: reason
        )

        success(payment: target_payment, message: "Payment restored successfully")
      end
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::PaymentRestorer] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    private

    def resolve_payment
      return payment if payment.present?

      Payment.find(payment_id)
    end

    def resolve_restorer
      User.find(restored_by_id)
    end

    # A payment still waiting for its money when it was cancelled is waiting again once restored.
    def status_before_cancellation(target_payment)
      change = target_payment.payment_audit_logs.where(action: "status_change").order(:id)
                             .filter_map { |log| JSON.parse(log.change_data.presence || "{}")["status"] }
                             .reverse.find { |status| status["to"] == "cancel" }

      change&.fetch("from", nil) == "pending" ? :pending : :success
    end

    def append_note(existing_notes, suffix)
      [ existing_notes.presence, suffix ].compact.join(" - ")
    end

    def payment_identifier_present
      errors.add(:payment_id, :blank) if payment.blank? && payment_id.blank?
    end

    def success(payment:, message:)
      Result.new(success?: true, payment: payment, errors: [], message: message)
    end

    def failure(message, errors = nil)
      Result.new(success?: false, payment: nil, errors: Array(errors || message), message: message)
    end
  end
end
