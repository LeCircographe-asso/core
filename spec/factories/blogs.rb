# frozen_string_literal: true

FactoryBot.define do
  factory :blog do
    title { 'Sample Blog Post' }
    published_at { Time.current }

    trait :draft do
      published_at { nil }
    end
  end
end
