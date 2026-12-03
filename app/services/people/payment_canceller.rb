# frozen_string_literal: true

require "ostruct"

module People
  class PaymentCanceller
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :payment, :errors, :message, keyword_init: true)

    attr_accessor :payment

    attribute :payment_id, :integer
    attribute :deleted_by_id, :integer
    attribute :reason, :string

    validates :deleted_by_id, presence: true
    validates :reason, presence: true
    validate :payment_identifier_present

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      target_payment = resolve_payment
      deleter = resolve_deleter

      return failure(I18n.t("services.errors.insufficient_permissions.generic")) unless deleter.can?("payments.correct")

      ActiveRecord::Base.transaction do
        # Reads the latest status under the write lock: a colleague may have just changed it.
        target_payment.reload
        return failure(I18n.t("services.errors.payment_already_cancelled")) if target_payment.status == "cancel"

        target_payment.audit_actor = deleter
        People::PaymentCoverage.new(target_payment).stop!(actor: deleter)
        target_payment.update!(status: :cancel, notes: append_note(target_payment.notes, "Cancelled: #{reason}"))

        ActiveSupport::Notifications.instrument(
          "payment.cancelled",
          payment_id: target_payment.id,
          person_id: target_payment.person_id,
          deleted_by_id: deleter.id,
          reason: reason
        )

        success(payment: target_payment, message: "Payment cancelled successfully")
      end
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::PaymentCanceller] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    private

    def resolve_payment
      return payment if payment.present?

      Payment.find(payment_id)
    end

    def resolve_deleter
      User.find(deleted_by_id)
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
