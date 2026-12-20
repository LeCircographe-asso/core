# frozen_string_literal: true

FactoryBot.define do
  factory :contribution_formula do
    association :membership_type
    # Raccourcis : la clé d'un tarif (Rate) et d'une formule d'origine (ContributionTerms::PRESETS).
    transient do
      rate_kind { "standard" }
      duration { :day }
      preset_terms { ContributionTerms::PRESETS.fetch(duration.to_s, {}) }
    end
    rate { Rate.for_key(rate_kind) }
    duration_value { preset_terms[:duration_value] }
    duration_unit { preset_terms[:duration_unit] }
    sessions_count { preset_terms[:sessions_count] }
    lendable { preset_terms.fetch(:lendable, false) }
    sequence(:name) { |n| "Test Plan #{n}" }
    price_cents { 800 }
    description { "Cotisation de test" }
    version { 1 }
    effective_from { Date.current }
    effective_until { nil }

    trait :day do
      duration { :day }
      sequence(:name) { |n| "Journée #{n}" }
      price_cents { 800 }
    end

    trait :trimester do
      duration { :trimester }
      sequence(:name) { |n| "Trimestre #{n}" }
      price_cents { 6000 }
    end

    trait :annual do
      duration { :annual }
      sequence(:name) { |n| "Annuel #{n}" }
      price_cents { 20_000 }
    end

    trait :pack10 do
      duration { :pack10 }
      sequence(:name) { |n| "Pack 10 séances #{n}" }
      price_cents { 7000 }
    end
  end
end
