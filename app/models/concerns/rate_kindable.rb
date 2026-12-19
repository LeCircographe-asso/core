# frozen_string_literal: true

module RateKindable
  extend ActiveSupport::Concern

  RATE_KINDS = %w[standard reduced].freeze

  included do
    belongs_to :rate, optional: true
    before_validation :match_rate_and_kind
    validates :rate_kind, presence: true, inclusion: { in: RATE_KINDS }
    delegate :requires_reason?, to: :rate

    # Les prix proposés à cette personne : un tarif qui demande un motif, seulement si elle y a droit.
    scope :at_rates_for, lambda { |person|
      person.reduced_rate_eligible? ? all : joins(:rate).where(rates: { requires_reason: false })
    }
  end

  def standard_rate?
    rate_kind == "standard"
  end

  def reduced_rate?
    rate_kind == "reduced"
  end

  def available_for?(person)
    person.present? && (!requires_reason? || person.reduced_rate_eligible?)
  end

  def rate_kind_humanized
    self.class.humanize_rate_kind(rate_kind)
  end

  def rate_kind_badge_class
    reduced_rate? ? "bg-amber-100 text-amber-800" : "bg-slate-100 text-slate-800"
  end

  # `rate` fait foi ; l'ancienne colonne rate_kind suit. Une ligne créée avec rate_kind seul trouve son tarif.
  def match_rate_and_kind
    if rate.nil? || (rate_kind_changed? && !rate_id_changed? && !rate.new_record?)
      self.rate = Rate.for_key(rate_kind)
    else
      self.rate_kind = rate.legacy_kind
    end
  end
  private :match_rate_and_kind

  class_methods do
    def rate_kind_options
      RATE_KINDS.map { |kind| [ humanize_rate_kind(kind), kind ] }
    end

    def humanize_rate_kind(kind)
      case kind.to_s
      when "standard"
        "Tarif standard"
      when "reduced"
        "Tarif réduit"
      else
        kind.to_s.humanize
      end
    end
  end
end
