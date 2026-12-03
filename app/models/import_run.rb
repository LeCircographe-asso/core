# frozen_string_literal: true

# Un lancement d'import CSV des adhérents (lot 1, S1–S3) : fichier, auteur, avancement et rapport ligne à ligne.
# Traité en arrière-plan (Imports::MemberImportJob) ; la page du rapport se rafraîchit pendant le traitement.
class ImportRun < ApplicationRecord
  belongs_to :user
  has_many :import_rows, -> { order(:line_number) }, dependent: :destroy, inverse_of: :import_run
  has_one_attached :file

  enum :status, { queued: 0, running: 1, completed: 2, failed: 3 }

  validates :filename, presence: true
  validates :file, presence: true, on: :create

  broadcasts_refreshes

  scope :recent, -> { order(created_at: :desc) }

  def in_progress?
    queued? || running?
  end

  # { "created" => 12, "conflict" => 2, ... } pour le résumé.
  def counts
    import_rows.unscope(:order).group(:status).count
  end
end
