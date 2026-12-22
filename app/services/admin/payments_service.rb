# frozen_string_literal: true

module Admin
  class PaymentsService
    # Whitelist: sort and direction come from the query string and end up in ORDER BY.
    SORTABLE_COLUMNS = %w[created_at total_cents status payment_method].freeze

    def initialize(params = {})
      @params = params
    end

    def call
      @filtered_payments = filtered # Cache to avoid multiple evaluations
      {
        period: @period,
        payments: sorted(@filtered_payments),
        total_amount: calculate_total_amount,
        total_donation: calculate_total_donation,
        total_offered: calculate_total_offered
      }
    end

    # Paiements filtrés, sans tri ni totaux (aussi lu par Exports::Payments).
    def filtered
      @period = PaymentPeriod.from(params)
      filtered_payments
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
        # Payer or beneficiary, like the "Paiements" tab of the member page.
        query = query.where(id: PaymentQuery.visible_to(person).select(:id)) if person
      end

      # Apply status filter
      query = query.where(status: params[:status]) if params[:status].present?

      # Apply payment method filter
      query = query.where(payment_method: params[:payment_method]) if params[:payment_method].present?

      # Restrict to payments that include a donation line (reporting dons)
      if ActiveModel::Type::Boolean.new.cast(params[:donations_only])
        query = query.joins(:payment_lines).where(payment_lines: { item_type: "Donation" }).distinct
      end

      # Période (mois en cours par défaut) : la date d'un paiement est sa date de création.
      query = query.where(created_at: @period.time_range) if @period.time_range

      # Apply search filter
      if params[:search].present?
        search_term = "%#{params[:search]}%"
        query = query.joins(:person)
                     .where(
                       "people.id IN (:names) OR people.email LIKE :term OR CAST(payments.total_cents AS TEXT) LIKE :term " \
                       "OR payments.total_cents = :cents",
                       names: PersonNameSearch.matching(params[:search]).select(:id), term: search_term,
                       cents: searched_cents
                     )
      end

      query
    end

    # « 15,50 », « 15.50 » ou « 15,50 € » : le montant tel qu'affiché. nil si ce n'est pas un montant.
    def searched_cents
      Priceable.euros_to_cents(params[:search]).nonzero?
    end

    def sorted(relation)
      column = params[:sort].to_s.delete_prefix("payments.")
      column = "created_at" unless SORTABLE_COLUMNS.include?(column)
      direction = params[:direction].to_s.downcase == "asc" ? :asc : :desc

      relation.order(column => direction)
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
