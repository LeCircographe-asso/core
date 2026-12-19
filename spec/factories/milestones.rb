# frozen_string_literal: true

FactoryBot.define do
  factory :milestone do
    sequence(:year, 2000)
    sequence(:title) { |n| "Repère #{n}" }
    body { "Ce qui s'est passé cette année-là." }

    trait :with_photo do
      photo { { io: Rails.root.join("app/assets/images/small/hero_01.webp").open, filename: "hero_01.webp", content_type: "image/webp" } }
    end
  end
end
