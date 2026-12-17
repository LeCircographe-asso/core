# frozen_string_literal: true

# L'import CSV inscrivait à la newsletter sans relier la fiche : l'export sortait sans nom ni prénom.
# Relie chaque inscription orpheline à la fiche de même email, sauf si la fiche en a déjà une.
class LinkNewsletterSubscribersToPeople < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL.squish
      UPDATE newsletter_subscribers
      SET person_id = (SELECT people.id FROM people
                       WHERE LOWER(people.email) = LOWER(newsletter_subscribers.email) AND people.deleted_at IS NULL
                       ORDER BY people.id LIMIT 1)
      WHERE person_id IS NULL
        AND NOT EXISTS (SELECT 1 FROM newsletter_subscribers AS linked
                        JOIN people ON people.id = linked.person_id
                        WHERE LOWER(people.email) = LOWER(newsletter_subscribers.email))
    SQL
  end

  # Rien à défaire : le lien ne change ni l'adresse ni l'état de l'inscription.
  def down; end
end
