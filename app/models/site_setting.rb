# frozen_string_literal: true

# A value the team changes from the back office instead of the code. Each key is listed in KEYS with
# the format it must have; config/association.yml keeps the default used while nothing is saved.
class SiteSetting < ApplicationRecord
  KEYS = {
    "whatsapp_url" => %r{\Ahttps://chat\.whatsapp\.com/[A-Za-z0-9]+\z}
  }.freeze

  belongs_to :updated_by, class_name: "User", optional: true

  validates :key, inclusion: { in: KEYS.keys }, uniqueness: true
  validate :value_has_the_expected_format

  after_commit { Rails.cache.delete(self.class.cache_key_for(key)) }

  def self.cache_key_for(key) = "site_setting/#{key}"

  # The saved value, or nil. Never raises: the maintenance page reads it too, even with the database away.
  def self.get(key)
    Rails.cache.fetch(cache_key_for(key), expires_in: 1.hour) { find_by(key: key.to_s)&.value.to_s }.presence
  rescue StandardError
    nil
  end

  def self.set!(key, value, by:)
    setting = find_or_initialize_by(key: key.to_s)
    previous = setting.value
    setting.update!(value: value.to_s.strip, updated_by: by)
    ActiveSupport::Notifications.instrument("site_setting.updated", key: key.to_s, updated_by_id: by&.id, from: previous, to: setting.value)
    setting
  end

  private

  def value_has_the_expected_format
    errors.add(:value, :invalid) unless KEYS[key]&.match?(value.to_s)
  end
end
