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

      def format_currency(amount_cents)
        return "0,00 €" if amount_cents.blank? || amount_cents.zero?

        number_to_currency(amount_cents / 100.0, unit: "€", separator: ",", delimiter: " ")
      end

      def total_amount_formatted
        format_currency(total_amount)
      end

      def total_donation_formatted
        format_currency(total_donation)
      end

      def total_offered_formatted
        format_currency(total_offered)
      end

      # « Montant total » est déjà la somme des +Payment.total_cents+ encaissés, hors offerts (adhésion + cotisation + don, etc.).
      # « Donations » est une ventilation (somme des lignes don) — elle ne doit pas s’ajouter aux revenus.
      def total_revenue
        total_amount
      end

      def total_revenue_formatted
        format_currency(total_revenue)
      end
    end
  end
end
