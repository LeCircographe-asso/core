# frozen_string_literal: true

class CreateMilestones < ActiveRecord::Migration[8.1]
  # The texts the About page had in its locale file: a site that is already online must not lose them.
  # A new database gets them, with demo photos, from db/seeds/milestones.rb.
  TEXTS = {
    2022 => [ "Ouverture du hangar", "Lancement des créneaux d'entraînement et installation des ateliers graphiques." ],
    2023 => [ "Premiers événements publics", "Plateaux partagés, expositions et ateliers ouverts au quartier." ],
    2024 => [ "Autogestion consolidée", "Conseil d'administration élargi et équipes bénévoles structurées." ],
    2025 => [ "Nouveaux partenariats & hors les murs", "Actions extérieures, collaborations et projets itinérants." ],
    2026 => [ "Saison active", "Nouvelles collaborations, accueil de compagnies et projets en cours." ],
    2027 => [ "Projets à définir", "Avec la communauté." ]
  }.freeze

  class Milestone < ActiveRecord::Base
    self.table_name = "milestones"
  end

  def up
    create_table :milestones do |t|
      t.integer :year, null: false, index: { unique: true }
      t.string :title, null: false
      t.text :body
      t.boolean :visible, null: false, default: true

      t.timestamps
    end

    TEXTS.each { |year, (title, body)| Milestone.create!(year:, title:, body:) }
  end

  def down
    drop_table :milestones
  end
end
