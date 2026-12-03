# frozen_string_literal: true

module Admin
  class PaymentsService
    # Whitelist: sort and direction come from the query string and end up in ORDER BY.
    SORTABLE_COLUMNS = %w[created_at total_cents status payment_method].freeze

    def initialize(params = {})
      @params = params
    end

    def call
      @filtered_payments = filtered_payments # Cache to avoid multiple evaluations
      {
        payments: sorted(@filtered_payments),
        total_amount: calculate_total_amount,
        total_donation: calculate_total_donation,
        total_offered: calculate_total_offered
      }
    end

    private

    attr_reader :params

    def base_query
      PaymentQuery.with_person_and_recorded_by
    end

    def filtered_payments
      query = base_query

      # Filter by person if person_id is provided
      if params[:person_id].present?
        person = Person.find_by(id: params[:person_id])
        query = query.where(person_id: person.id) if person
      end

      # Apply status filter
      query = query.where(status: params[:status]) if params[:status].present?

      # Apply payment method filter
      query = query.where(payment_method: params[:payment_method]) if params[:payment_method].present?

      # Restrict to payments that include a donation line (reporting dons)
      if ActiveModel::Type::Boolean.new.cast(params[:donations_only])
        query = query.joins(:payment_lines).where(payment_lines: { item_type: "Donation" }).distinct
      end

      # Apply date range filter
      start_date = parse_date(params[:start_date])
      end_date = parse_date(params[:end_date])
      query = query.where(created_at: start_date.beginning_of_day..end_date.end_of_day) if start_date && end_date

      # Apply search filter
      if params[:search].present?
        search_term = "%#{params[:search]}%"
        query = query.joins(:person)
                     .where(
                       "people.first_name LIKE ? COLLATE NOCASE OR people.last_name LIKE ? COLLATE NOCASE OR people.email LIKE ? COLLATE NOCASE OR CAST(payments.total_cents AS TEXT) LIKE ? COLLATE NOCASE",
                       search_term, search_term, search_term, search_term
                     )
      end

      query
    end

    def sorted(relation)
      column = params[:sort].to_s.delete_prefix("payments.")
      column = "created_at" unless SORTABLE_COLUMNS.include?(column)
      direction = params[:direction].to_s.downcase == "asc" ? :asc : :desc

      relation.order(column => direction)
    end

    def parse_date(value)
      Date.iso8601(value.to_s) if value.present?
    rescue Date::Error
      nil
    end

    # The filtered relation joins payment_lines (includes, donations_only): summing on it would count
    # a payment once per line, or drop equal amounts (distinct). Totals start from the ids instead.
    def listed_payments
      Payment.where(id: @filtered_payments.except(:includes).select(:id))
    end

    def calculate_total_amount
      listed_payments.received.sum(:total_cents)
    end

    def calculate_total_offered
      listed_payments.success.offered.sum(:total_cents)
    end

    def calculate_total_donation
      PaymentLine.where(payment_id: listed_payments.received.select(:id), item_type: "Donation").sum(:amount_cents)
    end
  end
end
