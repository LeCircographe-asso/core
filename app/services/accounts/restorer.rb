# frozen_string_literal: true

module Accounts
  # Brings back what Accounts::Deleter archived: the person record, and its web account when it has one.
  class Restorer < BaseService
    attribute :person_id, :integer
    attribute :restored_by_id, :integer

    validates :person_id, :restored_by_id, presence: true

    def call
      return failure(I18n.t("services.validation.invalid_data")) unless valid?

      person = Person.find(person_id)
      restored_by = User.find(restored_by_id)

      ActiveRecord::Base.transaction do
        person.restore! if person.archived?
        account_reopened = person.user&.deleted? || false
        person.user.restore! if account_reopened

        ActiveSupport::Notifications.instrument("person.restored", person_id: person.id, restored_by_id: restored_by.id, account: account_reopened)
      end
      success(person: person)
    rescue ActiveRecord::RecordNotFound, ActiveRecord::RecordInvalid => e
      failure(ErrorMessage.for(e))
    end
  end
end
