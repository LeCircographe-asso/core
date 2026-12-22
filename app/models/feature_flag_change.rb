# frozen_string_literal: true

# One flip of a switch on /admin/feature_flags: who, what, when. Never edited nor deleted:
# the latest row of a flag is its current state (see FeatureFlag).
class FeatureFlagChange < ApplicationRecord
  belongs_to :changed_by_user, class_name: "User", optional: true

  validates :flag, inclusion: { in: ->(_) { FeatureFlag::SWITCHES.keys.map(&:to_s) } }
  validates :enabled, inclusion: { in: [ true, false ] }

  scope :recent, -> { order(id: :desc) }

  # { "room_booking" => true, … }, only for the flags flipped at least once.
  def self.latest_states
    where(id: group(:flag).select("MAX(id)")).pluck(:flag, :enabled).to_h
  end

  def readonly?
    persisted?
  end
end
