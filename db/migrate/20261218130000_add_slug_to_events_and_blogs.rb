# frozen_string_literal: true

# Readable public addresses for events and articles (Sluggable). Additive: a nullable column,
# filled for existing rows, then NOT NULL + unique index. Down drops the column only.
class AddSlugToEventsAndBlogs < ActiveRecord::Migration[8.1]
  # Plain models: the migration must not depend on app code that may change later.
  class MigrationEvent < ActiveRecord::Base
    self.table_name = "events"
  end

  class MigrationBlog < ActiveRecord::Base
    self.table_name = "blogs"
  end

  def up
    { events: [ MigrationEvent, :name ], blogs: [ MigrationBlog, :title ] }.each do |table, (model, source)|
      add_column table, :slug, :string

      taken = Set.new
      model.reset_column_information
      model.order(:id).find_each do |record|
        base = record.public_send(source).to_s.parameterize.presence || table.to_s.singularize
        base = "#{table.to_s.singularize}-#{base}" if base.match?(/\A\d+\z/) # never an id look-alike
        slug = base
        suffix = 1
        slug = "#{base}-#{suffix += 1}" while taken.include?(slug)
        taken << slug
        record.update_columns(slug: slug)
      end

      change_column_null table, :slug, false
      add_index table, :slug, unique: true
    end
  end

  def down
    remove_column :events, :slug
    remove_column :blogs, :slug
  end
end
