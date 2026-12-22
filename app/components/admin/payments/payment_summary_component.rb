# frozen_string_literal: true

module Admin
  module Payments
    class PaymentSummaryComponent < ViewComponent::Base
      def initialize(payments:, total_amount: 0, total_donation: 0, total_offered: 0)
        @payments = payments
        @total_amount = total_amount
        @total_donation = total_donation
        @total_offered = total_offered
      end

      private

      attr_reader :payments, :total_amount, :total_donation, :total_offered

      def total_payments_count
        payments.count
      end

      def successful_payments_count
        payments.where(status: :success).count
      end

      def pending_payments_count
        payments.where(status: :pending).count
      end

      def cancelled_payments_count
        payments.where(status: :cancel).count
      end

      def total_amount_formatted
        helpers.euros(total_amount, decimals: true)
      end

      def total_donation_formatted
        helpers.euros(total_donation, decimals: true)
      end

      def total_offered_formatted
        helpers.euros(total_offered, decimals: true)
      end
    end
  end
end
