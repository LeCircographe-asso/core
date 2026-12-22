# frozen_string_literal: true

class Attendance < ApplicationRecord
  include Dateable

  belongs_to :person
  belongs_to :attendance_list, optional: true
  belongs_to :contribution, optional: true
  # Who ticked the person in (column user_id). Empty for attendances from before 2026-12-22 and for imports.
  belongs_to :recorded_by, class_name: "User", foreign_key: :user_id, optional: true, inverse_of: false

  validates :date, presence: true
  # Copie du type de la liste, pour que la base garantisse un seul entraînement par jour.
  enum :list_type, AttendanceList.list_types, default: :training, prefix: :at

  # Un entraînement par personne et par jour ; un événement ou une réunion le même jour est possible.
  # Le « like » d'un événement n'est pas une présence : il vit dans `EventInterest`.
  before_validation :copy_list_type
  validates :person_id, uniqueness: { scope: :date, conditions: -> { at_training }, message: :daily_presence_taken }, if: :at_training?
  validates :person_id, uniqueness: { scope: %i[date attendance_list_id], message: :daily_presence_taken }, unless: :at_training?

  before_create :set_date_if_missing
  after_create :decrement_contribution, if: -> { attendance_list_id.present? }
  # An open register page (admin/attendance_lists#show) reloads itself when someone checks in or is removed,
  # e.g. at the front desk while another volunteer watches the list.
  after_commit :broadcast_register_refresh, on: %i[create destroy]

  scope :by_person, ->(person) { where(person: person) }


  private

  def copy_list_type
    self.list_type = attendance_list.list_type if attendance_list
  end

  def broadcast_register_refresh
    broadcast_refresh_later_to(attendance_list) if attendance_list
  end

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
