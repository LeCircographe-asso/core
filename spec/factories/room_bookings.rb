# frozen_string_literal: true

FactoryBot.define do
  factory :room_booking do
    contact_name { "Ada Lovelace" }
    contact_email { "ada@example.com" }
    project_name { "Cie du Vent" }
    starts_on { Date.current + 10 }
    ends_on { Date.current + 12 }
  end
end
