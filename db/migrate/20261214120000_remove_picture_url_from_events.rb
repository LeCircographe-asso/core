# frozen_string_literal: true

# Events show their uploaded image, or a mood photo of the site: the old image address is no
# longer read nor editable. Stops rather than dropping an address still filled in.
# Rolling back recreates the empty column, not its values.
class RemovePictureUrlFromEvents < ActiveRecord::Migration[8.1]
  def up
    filled = select_value("SELECT COUNT(*) FROM events WHERE picture_url IS NOT NULL AND TRIM(picture_url) <> ''").to_i
    raise "#{filled} event(s) still have a picture_url: move them to an uploaded image first" if filled.positive?

    remove_column :events, :picture_url
  end

  def down
    add_column :events, :picture_url, :string
  end
end
