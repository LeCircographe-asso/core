# frozen_string_literal: true

module People
  # Le service qui vend `membership_type` à `person`, choisi par la règle unique
  # Person#membership_purchase_kind : nouvelle adhésion, renouvellement au lendemain de la fin de
  # l'actuelle, ou passage au nouveau type. nil si la personne est déjà couverte.
  # Même règle pour tous les écrans : la fiche membre l'encaisse seule (#call), l'accueil la
  # regroupe avec le reste du passage (#purchase!).
  module MembershipSale
    def self.for(person:, membership_type:, **payment)
      case person.membership_purchase_kind(membership_type)
      when :new
        MembershipCreator.new(person: person, membership_type_id: membership_type.id, **payment)
      when :renewal
        MembershipCreator.new(person: person, membership_type_id: membership_type.id, started_at: person.membership_renewal_date, **payment)
      when :upgrade
        MembershipUpgrader.new(person: person, new_membership_type_id: membership_type.id, **payment)
      end
    end
  end
end
