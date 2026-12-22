# frozen_string_literal: true

module Accounts
  class Deleter < BaseService
    attribute :person_id, :integer
    attribute :deleted_by_id, :integer
    attribute :reason, :string

    validates :person_id, presence: true
    validates :deleted_by_id, presence: true
    validates :reason, presence: true

    def call
      return failure(I18n.t("services.validation.invalid_data")) unless valid?

      begin
        ActiveRecord::Base.transaction do
          # Find the person and deleter
          person = Person.find(person_id)
          deleted_by = User.find(deleted_by_id)

          # Person#archive! refuses any person with financial data, whatever the role: no bypass here.
          return failure(I18n.t("services.errors.person_has_financial_data")) if person.has_financial_data?

          # Check permissions - super_admin can delete anyone
          return failure(I18n.t("services.errors.insufficient_permissions.generic")) if person.user.present? && !deleted_by.super_admin? && !deleted_by.has_higher_permissions?(person.user)

          # Archive the person (soft delete); never report success when nothing was archived.
          return failure(I18n.t("services.errors.person_not_archived")) unless person.archive!

          # An archived record keeps no open door: its web account is closed and its sessions end.
          account_closed = person.user&.archive! || false

          ActiveSupport::Notifications.instrument("person.archived", person_id: person.id, deleted_by_id: deleted_by.id, reason: reason,
                                                                     account: account_closed)
          success(person: person, message: "User deleted successfully")
        end
      rescue ActiveRecord::RecordNotFound => e
        failure(ErrorMessage.for(e))
      rescue ActiveRecord::RecordInvalid => e
        failure(ErrorMessage.for(e))
      rescue StandardError => e
        failure(ErrorMessage.for(e))
      end
    end

    # success et failure hérités de BaseService
  end
end
