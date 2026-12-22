# frozen_string_literal: true

module Admin
  module PaymentsHelper
    # Must stay aligned with Admin::PaymentsController::FILTER_PARAM_KEYS
    PAYMENTS_INDEX_QUERY_KEYS = %i[person_id status period start_date end_date search sort direction items payment_method donations_only].freeze

    def payments_index_query_filters(source)
      source.to_h.symbolize_keys.slice(*PAYMENTS_INDEX_QUERY_KEYS).compact_blank
    end

    def payment_period_label(period)
      scope = "admin.payments.period"
      range = period.range
      case period.kind
      when "week" then t("#{scope}.week", from: l(range.begin, format: "%d/%m"), to: l(range.end, format: "%d/%m/%Y"))
      when "month" then l(range.begin, format: "%B %Y").upcase_first
      when "quarter"
        number = (range.begin.month / 3) + 1
        number == 1 ? t("#{scope}.first_quarter", year: range.begin.year) : t("#{scope}.quarter", number: number, year: range.begin.year)
      when "year" then t("#{scope}.year", year: range.begin.year)
      else custom_period_label(range, scope)
      end
    end

    # Lien de la liste avec une autre période, en gardant les autres filtres (pas la page).
    def payments_period_path(filter_params, period_params)
      filters = payments_index_query_filters(filter_params).except(:period, :start_date, :end_date)
      admin_payments_path(filters.merge(period_params))
    end

    # Le formatage d'affichage d'une ligne de paiement (date, statut, montant, ...)
    # vit désormais dans Admin::Payments::PaymentDisplayComponent (voir _payment_row.html.erb),
    # pas ici — ce helper ne garde que les préoccupations de filtrage de la liste.

    private

    def custom_period_label(range, scope)
      return t("#{scope}.all") unless range

      from = range.begin && l(range.begin)
      to = range.end && l(range.end)
      if from && to then t("#{scope}.between", from: from, to: to)
      elsif from then t("#{scope}.since", from: from)
      else t("#{scope}.until", to: to)
      end
    end
  end
end
