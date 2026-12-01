# Lot 6 (G1–G3, G7) : albums de photos, rattachables à un événement ; une photo peut rester hors album.
class CreateGalleryAlbums < ActiveRecord::Migration[8.1]
  def change
    create_table :gallery_albums do |t|
      t.string :title, null: false
      t.string :slug, null: false
      t.text :description
      t.date :taken_on
      t.integer :status, default: 0, null: false
      t.integer :position, null: false
      t.references :event, foreign_key: true
      t.references :created_by_user, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :gallery_albums, :slug, unique: true
    add_index :gallery_albums, :status
    add_index :gallery_albums, :position

    add_reference :gallery_photos, :gallery_album, foreign_key: true
    add_column :gallery_photos, :caption, :string
  end
end
