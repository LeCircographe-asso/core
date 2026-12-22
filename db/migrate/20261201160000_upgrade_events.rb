# Lot 5 (décisions E1–E8, docs/domain/happy_path_flows.md) : une accroche + une description riche
# au lieu de trois champs de 72 caractères, horaires de fin, tarifs, jauge, lien de billetterie.
# « Description haute » devient l'accroche ; les autres textes sont fusionnés dans la description riche.
class UpgradeEvents < ActiveRecord::Migration[8.1]
  class MigrationEvent < ActiveRecord::Base
    self.table_name = "events"
  end

  class MigrationRichText < ActiveRecord::Base
    self.table_name = "action_text_rich_texts"
  end

  def up
    add_column :events, :summary, :string
    add_column :events, :ends_at, :datetime
    add_column :events, :price_cents, :integer
    add_column :events, :reduced_price_cents, :integer
    add_column :events, :capacity, :integer
    add_column :events, :ticketing_url, :string

    MigrationEvent.reset_column_information
    MigrationEvent.find_each do |event|
      event.update!(summary: event.upper_description.to_s.squish.truncate(160).presence)

      paragraphs = [ event.middle_description, event.bottom_description, event.description ].compact_blank
      next if paragraphs.empty?

      body = paragraphs.map { |text| "<p>#{ERB::Util.html_escape(text.strip).gsub("\n", '<br>')}</p>" }.join
      MigrationRichText.create!(name: "description", body: body, record_type: "Event", record_id: event.id)
    end

    remove_column :events, :upper_description
    remove_column :events, :middle_description
    remove_column :events, :bottom_description
    remove_column :events, :description
    remove_column :events, :is_demo
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "The three event descriptions were merged into one rich text."
  end
end
