# Seed des formules de cotisation (ContributionFormula).
puts "\nChargement des formules de cotisation (ContributionFormula)..."

# Récupérer l'admin pour l'audit
admin_user = User.find_by(system_role: "super_admin")

contribution_formulas = [
  {
    name: "Journée",
    **ContributionTerms::PRESETS.fetch("day"),
    price_cents: 400, # 4€
    description: "Accès pour une journée complète",
    version: 1,
    effective_from: Date.current,
    effective_until: nil,
    created_by_user: admin_user,
    change_reason: "Données initiales - Version 1"
  },
  {
    name: "Trimestriel",
    **ContributionTerms::PRESETS.fetch("trimester"),
    price_cents: 6000, # 60€
    description: "Accès pour un trimestre (3 mois)",
    version: 1,
    effective_from: Date.current,
    effective_until: nil,
    created_by_user: admin_user,
    change_reason: "Données initiales - Version 1"
  },
  {
    name: "Annuel",
    **ContributionTerms::PRESETS.fetch("annual"),
    price_cents: 12000, # 120€
    description: "Accès pour une année complète",
    version: 1,
    effective_from: Date.current,
    effective_until: nil,
    created_by_user: admin_user,
    change_reason: "Données initiales - Version 1"
  },
  {
    name: "Carnet de 10",
    **ContributionTerms::PRESETS.fetch("pack10"),
    price_cents: 3000, # 30€
    description: "10 séances, sans expiration",
    version: 1,
    effective_from: Date.current,
    effective_until: nil,
    created_by_user: admin_user,
    change_reason: "Données initiales - Version 1"
  }
]

contribution_formulas.each do |attrs|
  formula = ContributionFormula.create!(attrs)
  puts "  - #{formula.name} (#{formula.price_euros}€) — version #{formula.version}"
end

puts "  #{ContributionFormula.count} formules de cotisation créées."
