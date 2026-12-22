# frozen_string_literal: true

module Exports
  # "Tous les utilisateurs": one row per person on file, with the web account's address when there is one.
  class People < Base
    export_version 1

    column(:id, &:id)
    column(:first_name, &:first_name)
    column(:last_name, &:last_name)
    column(:email, &:email)
    column(:email_address) { |person| person.user&.email_address }
    column(:birth_date, &:birth_date)
    column(:address, &:address)
    column(:zip_code, &:zip_code)
    column(:town, &:town)
    column(:phone, &:phone)
    column(:occupation, &:occupation)
    column(:specialty, &:specialty)
    column(:newsletter_subscribed, &:newsletter_subscribed?)
    column(:created_at, &:created_at)

    private

    def scope
      Person.active.includes(:newsletter_subscriber, :user)
    end
  end
end
