# frozen_string_literal: true

# Un prix du catalogue est vendu à un tarif (Rate) : Plein, Réduit, ou ceux qu'un admin ajoute.
module RateKindable
  extend ActiveSupport::Concern

  included do
    belongs_to :rate
    # Sans tarif choisi : le plein tarif.
    before_validation { self.rate ||= Rate.for_key(:standard) }
    delegate :requires_reason?, to: :rate

    # Les prix proposés à cette personne : un tarif qui demande un motif, seulement si elle y a droit.
    scope :at_rates_for, lambda { |person|
      person.reduced_rate_eligible? ? all : joins(:rate).where(rates: { requires_reason: false })
    }
  end

  def available_for?(person)
    person.present? && (!requires_reason? || person.reduced_rate_eligible?)
  end
end
