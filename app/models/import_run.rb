# frozen_string_literal: true

# Un lancement d'import CSV des adhérents (lot 1, S1–S3) : fichier, auteur, avancement et rapport ligne à ligne.
# Traité en arrière-plan (Imports::MemberImportJob). La page du rapport se recharge à chaque changement d'étape
# (en attente, en cours, terminé) ; entre les deux, seule la carte d'avancement est remplacée en direct.
class ImportRun < ApplicationRecord
  include BroadcastsRecentActivity

  broadcasts_recent_activity on_change_of: %i[status]

  belongs_to :user
  has_many :import_rows, -> { order(:line_number) }, dependent: :destroy, inverse_of: :import_run
  has_one_attached :file

  enum :status, { queued: 0, running: 1, completed: 2, failed: 3 }

  validates :filename, presence: true
  validates :file, presence: true, on: :create

  after_update_commit :broadcast_refresh_later, if: :saved_change_to_status?

  scope :recent, -> { order(created_at: :desc) }

  def in_progress?
    queued? || running?
  end

  # Appelé par Imports::MemberImportService pendant le traitement.
  def broadcast_progress
    broadcast_replace_to self, target: "import_run_progress", partial: "admin/import_runs/progress", locals: { run: self }
  end

  # Secondes restantes estimées d'après le rythme déjà observé ; nil tant qu'il est trop tôt pour estimer.
  def seconds_remaining
    return unless running? && started_at && processed_rows.to_i >= 5

    elapsed = Time.current - started_at
    (elapsed / processed_rows * (total_rows - processed_rows)).ceil
  end

  def duration
    finished_at - started_at if started_at && finished_at
  end

  # { "created" => 12, "conflict" => 2, ... } pour le résumé.
  def counts
    import_rows.unscope(:order).group(:status).count
  end
end
