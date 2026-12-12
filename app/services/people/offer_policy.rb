# frozen_string_literal: true

module People
  # Offrir demande une raison. Une adhésion : toute personne qui vend (memberships.offer) ; une
  # cotisation : les admins (items.offer).
  class OfferPolicy
    PERMISSIONS = {
      "membership" => "memberships.offer", "membership_upgrade" => "memberships.offer",
      "contribution" => "items.offer", "contribution_upgrade" => "items.offer"
    }.freeze

    def self.validate!(recorded_by:, person:, offer_type:, offer_reason:, contribution_formula: nil)
      new(
        recorded_by: recorded_by,
        person: person,
        offer_type: offer_type,
        offer_reason: offer_reason,
        contribution_formula: contribution_formula
      ).validate!
    end

    def initialize(recorded_by:, person:, offer_type:, offer_reason:, contribution_formula: nil)
      @recorded_by = recorded_by
      @person = person
      @offer_type = offer_type
      @offer_reason = offer_reason
      @contribution_formula = contribution_formula
    end

    def validate!
      raise I18n.t("services.errors.offer_restricted.#{offer_type.delete_suffix("_upgrade")}") unless allowed_actor?
      raise I18n.t("services.errors.offer_needs_reason") if offer_reason.blank?

      audit!
      true
    end

    private

    attr_reader :recorded_by, :person, :offer_type, :offer_reason, :contribution_formula

    def allowed_actor?
      recorded_by.can?(PERMISSIONS.fetch(offer_type))
    end

    def audit!
      Rails.logger.info "OFFER AUDIT: #{recorded_by.email} offered #{offer_type} to #{person.full_name} (#{person.id}) - Reason: #{offer_reason}"
    end
  end
end
