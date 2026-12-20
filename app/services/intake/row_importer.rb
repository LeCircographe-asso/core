# frozen_string_literal: true

module Intake
  # Writes one form with the rules of the members' CSV import (who is already known, renewals, chain of
  # numbers), plus the pass and its tickets. What differs: the Basic membership exists, and no payment is
  # recorded. The form does not say how it was paid: payments come in a second pass, and until then these
  # memberships show as "without payment" in the admin.
  class RowImporter < Imports::MemberRowImporter
    def initialize(form:, catalogue: Catalogue.new)
      super(row: form.member_row, recorded_by: nil)
      @form = form
      @catalogue = catalogue
    end

    def value_problem
      I18n.t("imports.rows.birth_date_invalid", value: row.data["birth_date"]) unless row.birth_date_acceptable?
    end

    # Own savepoint: a refused form leaves nothing behind, even inside the transaction of a dry run.
    def create_person!(...) = in_savepoint { super }
    def attach_to!(...) = in_savepoint { super }
    def renew!(...) = in_savepoint { super }

    private

    attr_reader :form, :catalogue

    def in_savepoint(&) = ActiveRecord::Base.transaction(requires_new: true, &)

    # A form imported before stays known even if the member's number was changed since.
    def number_owner
      Membership.find_by(legacy_number: row.member_number)&.person || super
    end

    def match = @match ||= catalogue.match(form)

    def membership_type
      match.membership_type || raise(Error, I18n.t("intake.issues.no_price"))
    end

    def add_membership(person)
      super
      person.memberships.order(:id).last.update!(provenance)
      add_contribution(person) if form.pass?
    end

    def record_payment(_person, _membership, _type) = nil

    def add_contribution(person)
      formula = match.formula || raise(Error, I18n.t("intake.issues.unknown_pass", value: form["pass_product"]))
      raise Error, I18n.t("intake.issues.pass_needs_circus") unless membership_type.opens_training?
      raise Error, I18n.t("intake.issues.pass_already_running") if person.contributions.usable.exists?

      terms = People::ContributionPayloadBuilder.call(formula, reference_date: row.payment_date)
      remaining = remaining_sessions(formula)
      contribution = person.contributions.create!(
        contribution_formula: formula, purchased_at: row.payment_date.in_time_zone, created_at: row.payment_date,
        expires_at: terms[:expires_at], sessions_remaining: remaining, status: status_of(remaining, terms[:expires_at]), **provenance
      )
      add_attendances(person, contribution)
    end

    def remaining_sessions(formula)
      return unless formula.limited_sessions?

      remaining = formula.sessions_count - form.tickets.size
      raise Error, I18n.t("intake.issues.too_many_tickets", used: form.tickets.size, count: formula.sessions_count) if remaining.negative?

      remaining
    end

    def status_of(remaining, expires_at)
      return :consumed if remaining&.zero?

      expires_at && expires_at.to_date < Date.current ? :expired : :active
    end

    # Without a register: the sessions are already counted above, and the registers of these days stay as they were.
    def add_attendances(person, contribution)
      known = person.attendances.at_training.pluck(:date)
      (form.ticket_dates - known).each { |date| person.attendances.create!(date:, contribution:, **provenance) }
    end

    def provenance
      { legacy_number: row.member_number, import_source: SOURCE, imported_at: Time.current }
    end
  end
end
