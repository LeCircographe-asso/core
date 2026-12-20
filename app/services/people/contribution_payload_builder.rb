# frozen_string_literal: true

module People
  # Ce qu'une cotisation reçoit à l'achat : voir ContributionTerms.
  class ContributionPayloadBuilder
    def self.call(contribution_formula, reference_date: Date.current)
      { sessions_remaining: contribution_formula.sessions_count, expires_at: contribution_formula.expires_at_from(reference_date) }
    end
  end
end
