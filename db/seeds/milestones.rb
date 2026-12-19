Milestone.destroy_all

# Photos de démonstration, prises parmi celles du site : à remplacer depuis l'admin par de vraies photos
# de l'année. Fichier absent : le repère est créé sans photo, et la page affiche l'année sur fond vert.
milestones_data = [
  { year: 2022, photo: "hero_14.webp", title: "Ouverture du hangar",
    body: "Lancement des créneaux d'entraînement et installation des ateliers graphiques." },
  { year: 2023, photo: "hero_06.webp", title: "Premiers événements publics",
    body: "Plateaux partagés, expositions et ateliers ouverts au quartier." },
  { year: 2024, photo: "hero_19.webp", title: "Autogestion consolidée",
    body: "Conseil d'administration élargi et équipes bénévoles structurées." },
  { year: 2025, photo: "hero_03.webp", title: "Nouveaux partenariats & hors les murs",
    body: "Actions extérieures, collaborations et projets itinérants." },
  { year: 2026, photo: "hero_02.webp", title: "Saison active",
    body: "Nouvelles collaborations, accueil de compagnies et projets en cours." },
  { year: 2027, photo: "hero_15.webp", title: "Projets à définir",
    body: "Avec la communauté." }
]

milestones_data.each do |attrs|
  milestone = Milestone.new(attrs.except(:photo))
  path = Rails.root.join("app/assets/images", attrs[:photo])

  if path.exist?
    milestone.photo.attach(io: StringIO.new(path.binread), filename: attrs[:photo], content_type: "image/webp")
  else
    warn "  ⚠️ milestones.rb : #{attrs[:photo]} introuvable, repère #{attrs[:year]} créé sans photo"
  end
  milestone.save!
end

puts "  #{Milestone.count} points de repère créés."
