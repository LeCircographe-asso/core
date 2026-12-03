# frozen_string_literal: true

class Attendance < ApplicationRecord
  include Dateable

  belongs_to :person
  belongs_to :attendance_list, optional: true
  belongs_to :contribution, optional: true

  validates :date, presence: true
  # Une présence par personne et par jour. Le « like » d'un événement n'est pas
  # une présence : il vit dans `EventInterest`.
  validates :person_id, uniqueness: { scope: :date, message: :daily_presence_taken }

  before_create :set_date_if_missing
  after_create :decrement_contribution, if: -> { attendance_list_id.present? }

  scope :by_person, ->(person) { where(person: person) }


  private

  def set_date_if_missing
    self.date ||= Date.current
  end

  def decrement_contribution
    return unless contribution

    # Reads the latest count under the write lock, so that two check-ins never use the same session.
    return if contribution.reload.use_session!(person)

    errors.add(:base, :contribution_unusable)
    raise ActiveRecord::RecordInvalid, self
  end
end
