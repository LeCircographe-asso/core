# frozen_string_literal: true

module People
  # Le service qui vend `contribution_formula` à `person`, choisi par la règle unique
  # Person#contribution_purchase_kind : nouvelle cotisation, ou passage depuis celle en cours.
  # nil si la personne est déjà couverte. Même principe que People::MembershipSale.
  module ContributionSale
    def self.for(person:, contribution_formula:, **payment)
      case person.contribution_purchase_kind(contribution_formula)
      when :new
        ContributionCreator.new(person: person, contribution_formula_id: contribution_formula.id, **payment)
      when :upgrade
        ContributionUpgrader.new(person: person, from_contribution_id: person.usable_contributions.first.id,
                                 to_formula_id: contribution_formula.id, **payment)
      end
    end
  end
end
