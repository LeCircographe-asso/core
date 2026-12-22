# frozen_string_literal: true

# Un article sans date de publication est un brouillon. Ceux qui existent étaient tous visibles :
# ils restent publiés, à la date que le site affichait déjà.
class AddPublishedAtToBlogs < ActiveRecord::Migration[8.1]
  def up
    add_column :blogs, :published_at, :datetime
    execute "UPDATE blogs SET published_at = created_at"
    add_index :blogs, :published_at
  end

  # Attention : sans cette colonne, les brouillons redeviennent visibles de tous.
  def down
    remove_index :blogs, :published_at
    remove_column :blogs, :published_at
  end
end
