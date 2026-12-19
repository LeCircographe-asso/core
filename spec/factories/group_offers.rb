# frozen_string_literal: true

FactoryBot.define do
  factory :group_offer do
    membership_category { MembershipCategory.for_key(:circus) }
    sequence(:name) { |n| "Famille #{n}" }
    people_count { 3 }
    price_cents { 2500 }
    effective_from { Date.current }
  end
end
