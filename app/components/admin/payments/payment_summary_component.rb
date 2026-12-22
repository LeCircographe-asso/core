# frozen_string_literal: true

module Admin
  module Payments
    # Band above the payment list (2026-12-23): the figures are the status filters of the list,
    # the one in use in violet; then one line for the money listed.
    class PaymentSummaryComponent < ViewComponent::Base
      STATUSES = %w[success pending cancel].freeze

      def initialize(status_counts: {}, filter_params: {}, total_amount: 0, total_donation: 0, total_offered: 0)
        @status_counts = status_counts.transform_keys(&:to_s)
        @filter_params = filter_params.to_h.with_indifferent_access
        @total_amount = total_amount
        @total_donation = total_donation
        @total_offered = total_offered
      end

      private

      attr_reader :status_counts, :filter_params, :total_amount, :total_donation, :total_offered

      # [status param, label, count]
      def filters
        [ [ "", t("admin.payments.summary.all"), status_counts.values.sum ] ] +
          STATUSES.map { |status| [ status, t("admin.payments.summary.#{status}"), status_counts.fetch(status, 0) ] }
      end

      def current_status
        filter_params[:status].to_s
      end

      def filter_path(status)
        helpers.admin_payments_path(filter_params.except(:page, :status).merge(status: status.presence).compact_blank)
      end

      def total_amount_formatted = helpers.euros(total_amount, decimals: true)
      def total_donation_formatted = helpers.euros(total_donation, decimals: true)
      def total_offered_formatted = helpers.euros(total_offered, decimals: true)
    end
  end
end
