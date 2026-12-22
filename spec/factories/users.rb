# frozen_string_literal: true

FactoryBot.define do
  factory :user do
    sequence(:email_address) { |n| "user#{n}@example.com" }
    password { 'piste-aux-etoiles-42' }
    password_confirmation { 'piste-aux-etoiles-42' }
    cgu { true }
    privacy_policy { true }
    terms_accepted_at { Time.current }
    privacy_accepted_at { Time.current }
    system_role { :no_role }

    trait :admin do
      system_role { :admin }
    end

    trait :super_admin do
      system_role { :super_admin }
    end

    trait :volunteer do
      system_role { :volunteer }
    end
  end
end
