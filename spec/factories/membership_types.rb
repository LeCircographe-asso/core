# frozen_string_literal: true

FactoryBot.define do
  factory :membership_type do
    sequence(:name) { |n| "Membership Type #{n}" }
    # Raccourcis : la clé d'une adhésion (MembershipCategory) et d'un tarif (Rate) d'origine.
    transient do
      category { :basic }
      rate_kind { "standard" }
    end
    membership_category { MembershipCategory.for_key(category) }
    rate { Rate.for_key(rate_kind) }
    price_cents { 1500 }
    description { "Adhésion de test" }
    version { 1 }
    effective_from { Date.current }
    effective_until { nil }

    trait :basic do
      category { :basic }
      sequence(:name) { |n| "Adhésion Basique #{n}" }
      price_cents { 1500 }
    end

    trait :circus do
      category { :circus }
      sequence(:name) { |n| "Adhésion Cirque Complète #{n}" }
      price_cents { 2500 }
    end

    trait :circus_reduced do
      category { :circus }
      rate_kind { "reduced" }
      sequence(:name) { |n| "Adhésion Cirque Réduite #{n}" }
      price_cents { 2000 }
    end

    trait :with_membership do
      after(:create) do |membership_type|
        person = create(:person)
        create(:membership, person: person, membership_type: membership_type)
      end
    end
  end
end
