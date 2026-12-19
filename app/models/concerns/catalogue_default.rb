# frozen_string_literal: true

# Catalogue row the code knows by a fixed `key` (MembershipCategory "circus", Rate "reduced"…), next to
# the rows an admin adds, which have none. The migration creates them in an existing database; a database
# loaded from the schema (tests, new installation) gets each one the first time it is needed.
module CatalogueDefault
  extend ActiveSupport::Concern

  included do
    validates :name, presence: true
    validates :key, uniqueness: true, allow_nil: true
    validates :rank, numericality: { only_integer: true }
  end

  class_methods do
    # nil for a key the code does not know.
    def for_key(key)
      defaults = self::DEFAULTS[key.to_s]
      find_or_create_by!(key: key.to_s) { |row| row.assign_attributes(defaults) } if defaults
    end
  end
end
