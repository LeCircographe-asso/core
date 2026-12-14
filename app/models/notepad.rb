# frozen_string_literal: true

# Bloc-notes partagé de l'accueil (tableau de bord admin). Une seule ligne, écrite par le personnel.
# Le texte est affiché échappé (shared/_notepad) : jamais de HTML.
class Notepad < ApplicationRecord
  # Ancien emplacement, lu une fois pour ne pas perdre la note en place au déploiement.
  LEGACY_CACHE_KEY = "notepad"

  belongs_to :updated_by, class_name: "User", optional: true

  # Toujours la ligne d'id 1 : si deux requêtes la créent en même temps, la clé primaire refuse la seconde,
  # qui relit la première. Il ne peut donc pas exister deux bloc-notes.
  SINGLETON_ID = 1

  def self.current
    find_by(id: SINGLETON_ID) || create!(id: SINGLETON_ID, body: Rails.cache.read(LEGACY_CACHE_KEY).to_s)
  rescue ActiveRecord::RecordNotUnique
    find(SINGLETON_ID)
  end
end
