# frozen_string_literal: true

class ContributionStatusBadgeComponent < ViewComponent::Base
  def initialize(person:)
    @person = person
  end

  def badge_class
    if has_active_contributions?
      "px-2 py-1 inline-block text-xs leading-tight font-semibold rounded-full bg-indigo-100 text-indigo-800 cursor-help text-center"
    else
      "px-2 py-1 inline-block text-xs leading-tight font-semibold rounded-full bg-gray-100 text-gray-800 text-center"
    end
  end

  def badge_text
    return t("contribution_badge.none") unless has_active_contributions?
    return active_contribution.contribution_formula.duration_humanized unless active_contribution.pack?

    left = active_contribution.sessions_remaining
    safe_join([ tag.div(t("contribution_badge.sessions", count: left), class: "block"), tag.div(t("contribution_badge.left", count: left), class: "text-xs opacity-75") ])
  end

  # « Trimestriel : séances illimitées pendant 90 jours. Expire le 12/03/2027 »
  def tooltip_text
    return "" unless has_active_contributions?

    formula = active_contribution.contribution_formula
    text = t("contribution_badge.tooltip", name: formula.duration_humanized, terms: formula.terms)
    return text if active_contribution.expires_at.nil? || formula.same_day?

    "#{text} #{t("contribution_badge.expires_on", date: active_contribution.expires_at.strftime("%d/%m/%Y"))}"
  end

  def has_active_contributions?
    person.currently_active_contributions.any?
  end

  private

  attr_reader :person

  def active_contribution
    person.currently_active_contributions.first
  end
end
