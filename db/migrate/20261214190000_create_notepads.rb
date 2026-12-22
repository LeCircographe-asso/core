# frozen_string_literal: true

# Bloc-notes de l'accueil, jusqu'ici dans Rails.cache (Solid Cache), qui peut l'effacer en faisant de la place.
# Une seule ligne ; son contenu actuel est repris du cache à la première lecture (Notepad.current).
class CreateNotepads < ActiveRecord::Migration[8.1]
  def change
    create_table :notepads do |t|
      t.text :body, null: false, default: ""
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
  end
end
