# frozen_string_literal: true

# Bloc-notes partagé de l'accueil (tableau de bord admin). Une seule ligne, écrite par le personnel.
# Le texte est affiché échappé (shared/_notepad) : jamais de HTML.
class Notepad < ApplicationRecord
  # Ancien emplacement, lu une fois pour ne pas perdre la note en place au déploiement.
  LEGACY_CACHE_KEY = "notepad"

  belongs_to :updated_by, class_name: "User", optional: true

  def self.current
    first || create!(body: Rails.cache.read(LEGACY_CACHE_KEY).to_s)
  rescue ActiveRecord::RecordNotUnique
    first!
  end
end
