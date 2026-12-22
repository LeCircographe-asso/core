# frozen_string_literal: true

class AttendanceList < ApplicationRecord
  include Statusable
  include Dateable

  belongs_to :event, optional: true
  has_many :attendances, dependent: :destroy

  # Name, status or date changed by someone else: an open register page reloads itself.
  broadcasts_refreshes

  enum :list_type, { training: 0, event: 1, meeting: 2 }, default: :training

  enum :status, { open: 0, close: 1, archived: 2 }, default: :open

  validates :name, presence: true
  validates :start_date, presence: true
  validates :end_date, presence: true

  # Open registers whose day is over. Nothing else closes a register: AttendanceListsClosingJob does it every night.
  scope :day_over, -> { open.where(end_date: ...Time.current) }

  def self.close_finished!
    day_over.to_a.each { |list| list.update!(status: :close) }
  end
  validate :end_after_start
  # Attendances follow the rules of their type (sessions used, one training per day).
  validate :type_fixed_once_used, on: :update

  before_validation :set_default_name, if: -> { name.blank? }

  private

  def end_after_start
    return unless start_date.present? && end_date.present? && end_date <= start_date

    errors.add(:end_date, "doit être après la date de début")
  end

  def type_fixed_once_used
    errors.add(:list_type, :fixed_once_used) if list_type_changed? && attendances.exists?
  end

  def set_default_name
    return if start_date.blank?

    self.name = case list_type
    when "training"
                  "Registre de présence #{start_date.strftime('%d/%m/%Y')}"
    when "event"
                  "Événement du #{start_date.strftime('%d/%m/%Y')}"
    when "meeting"
                  "Réunion du #{start_date.strftime('%d/%m/%Y')}"
    else
                  "Liste de présence ##{id || Time.current.to_i}"
    end
  end
end
