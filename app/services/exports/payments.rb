# frozen_string_literal: true

module Exports
  # Une ligne par paiement : ce que montre la liste des paiements, avec ses filtres (statut, méthode, recherche,
  # dons uniquement, personne). La période passe par from/to, comme pour les autres exports.
  class Payments < Base
    export_version 1
    period_on Payment, :created_at
    filter_on :status, :payment_method, :search, :donations_only, :person_id

    column(:payment_uuid, &:uuid)
    column(:paid_at, &:created_at)
    column(:payment_status, &:status)
    column(:payment_method, &:payment_method)
    column(:total_euros) { |payment| euros(payment.total_cents) }
    column(:donation_euros) { |payment| euros(payment.payment_lines.select { |line| line.item_type == "Donation" }.sum(&:amount_cents)) }
    column(:details) { |payment| payment.payment_lines.map(&:item_description).compact_blank.join(" | ") }
    person_columns(:payer, &:person)
    column(:recorded_by_user_id, &:recorded_by_id)
    column(:offer_reason, &:offer_reason)
    column(:anonymized) { |payment| payment.anonymized_at.present? }

    private

    # Les filtres de la liste donnent les ids : « dons uniquement » joint les lignes de don, qui ne doivent
    # pas devenir les seules lignes chargées pour le détail.
    def scope
      Payment.where(id: Admin::PaymentsService.new(filters.merge(period: "all")).filtered.select(:id))
             .includes(:person, :payment_lines)
    end

    def preload(batch)
      PaymentLine.preload_for_display(batch.flat_map(&:payment_lines))
    end
  end
end
