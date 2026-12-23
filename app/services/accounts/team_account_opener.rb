# frozen_string_literal: true

module Accounts
  # A role chosen on a record that has no web account yet (decision of 2026-12-22): the account is
  # created with that role and the person receives the link to choose a password. Naming a volunteer
  # or an admin among the existing records no longer waits for the person to activate an account first.
  # Same rank rules as a role change: only a role the author may give, never "no role".
  class TeamAccountOpener
    Result = Struct.new(:success?, :message, :user, keyword_init: true)

    def initialize(person:, system_role:, opened_by:)
      @person = person
      @system_role = system_role.to_s
      @opened_by = opened_by
    end

    def call
      problem = refusal
      return Result.new(success?: false, message: problem) if problem

      created = People::UserAccountCreator.new(person: person, system_role: system_role, created_by_admin: true).call
      return Result.new(success?: false, message: created.message) unless created.success?

      ActiveSupport::Notifications.instrument(
        "user.role_changed",
        user_id: created.user.id, person_id: person.id, changed_by_id: opened_by.id, from: nil, to: system_role, account_created: true
      )
      Result.new(success?: true, user: created.user,
                 message: I18n.t("admin.roles.account_opened.success", name: person.full_name, email: person.email))
    end

    private

    attr_reader :person, :system_role, :opened_by

    def refusal
      scope = "admin.roles.account_opened"
      return I18n.t("services.errors.insufficient_permissions.generic") unless allowed_role?
      return I18n.t("#{scope}.archived") if person.archived?
      return I18n.t("#{scope}.has_account") if person.user
      return I18n.t("#{scope}.needs_email") if person.email.blank?

      I18n.t("#{scope}.email_taken") if User.exists?(email_address: person.email.downcase)
    end

    def allowed_role?
      system_role != "no_role" && opened_by.can?("roles.assign") && opened_by.can_assign_role?(system_role)
    end
  end
end
