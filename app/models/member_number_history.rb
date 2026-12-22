# frozen_string_literal: true

class MemberNumberHistory < ApplicationRecord
  belongs_to :person

  validates :member_number, presence: true, uniqueness: true
  validates :membership_type, presence: true, inclusion: { in: %w[Cirque Basique] }
  validates :year, presence: true, numericality: { greater_than: 2000, less_than: 2100 }
  validates :assigned_at, presence: true

  scope :current, -> { where(replaced_at: nil) }
  scope :historical, -> { where.not(replaced_at: nil) }

  # Marque ce numéro comme remplacé
  def mark_as_replaced!
    update!(replaced_at: Time.current)
  end

  # Vérifie si c'est le numéro actuel
  def current?
    replaced_at.nil?
  end

  # Retourne la durée d'utilisation
  def duration
    end_time = replaced_at || Time.current
    end_time - assigned_at
  end

  # Retourne les détails du numéro
  def parsed_number
    MemberNumbers.parse(member_number)
  end
end
