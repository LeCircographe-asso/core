# frozen_string_literal: true

class BugReport < ApplicationRecord
  include AttachedImageValidatable

  enum :status, { new_report: 0, in_progress: 1, resolved: 2, wont_fix: 3 }, default: :new_report
  enum :device_type, { mobile: "mobile", desktop: "desktop" }, validate: { allow_nil: true }
  enum :display_mode, { browser: "browser", standalone: "standalone" }, validate: { allow_nil: true }
  enum :reporter_role, { super_admin: "super_admin", admin: "admin", volunteer: "volunteer", no_role: "no_role" }, validate: { allow_nil: true }
  enum :source, { user_report: 0, automatic: 1 }, default: :user_report

  belongs_to :person, optional: true
  belongs_to :updated_by_user, class_name: "User", optional: true
  has_one_attached :screenshot

  validates :note, presence: true
  validate :validate_screenshot

  OPEN_STATUSES = %w[new_report in_progress].freeze
  # What the admin list tells apart: a message from someone, a real failure (request or job), a 404.
  KINDS = %w[server_error user_report not_found].freeze
  NOT_FOUND_TYPE = "server_not_found"
  private_constant :NOT_FOUND_TYPE

  # Last seen first: an old error that comes back goes to the top.
  scope :ordered, -> { order(Arel.sql("COALESCE(bug_reports.last_occurred_at, bug_reports.created_at) DESC"), id: :desc) }

  # "open", "all" or one of the statuses.
  scope :with_status_filter, lambda { |filter|
    case filter
    when "all" then all
    when "open" then where(status: OPEN_STATUSES)
    else where(status: filter)
    end
  }

  # The type of an automatic report only lives in js_errors (record_automatic!).
  scope :of_kind, lambda { |kind|
    case kind
    when "user_report" then user_report
    when "not_found" then automatic.where("json_extract(bug_reports.js_errors, '$[0].type') = ?", NOT_FOUND_TYPE)
    when "server_error" then automatic.where("json_extract(bug_reports.js_errors, '$[0].type') IS NOT ?", NOT_FOUND_TYPE)
    else all
    end
  }

  def kind
    return "user_report" if user_report?

    not_found? ? "not_found" : "server_error"
  end

  def not_found?
    automatic? && js_errors&.first&.dig("type") == NOT_FOUND_TYPE
  end

  def last_seen_at
    last_occurred_at || created_at
  end

  # Exceptions volontairement exclues du reporting automatique : bruit connu (scans de bots,
  # sessions expirées) plutôt que de vrais bugs applicatifs — les inclure noierait le signal.
  AUTO_REPORT_NOISE_EXCEPTIONS = %w[
    ActionController::InvalidAuthenticityToken
    ActionController::BadRequest
    ActionController::UnknownFormat
    ActionDispatch::Http::Parameters::ParseError
  ].freeze

  AUTO_REPORT_DEDUP_WINDOW = 15.minutes

  # Point d'entrée du reporting automatique (config/initializers/automatic_bug_reporting.rb via
  # Support::AutomaticBugReportJob). Regroupe les occurrences répétées de la même erreur sur le
  # même type de page (fenêtre de 15 min) au lieu de créer une ligne par requête — un bug qui
  # boucle ne doit pas noyer la table.
  def self.record_automatic!(error_class:, message:, kind:, path: nil, backtrace: nil, user_agent: nil, person_id: nil, reporter_role: nil)
    return if AUTO_REPORT_NOISE_EXCEPTIONS.include?(error_class)

    fingerprint = Digest::SHA256.hexdigest("#{error_class}:#{normalize_path_for_fingerprint(path)}")
    # last_occurred_at, jamais updated_at : updated_at bouge aussi quand un admin modifie
    # juste le statut (Admin::BugReportsController#update), ce qui rendrait n'importe quel
    # vieux ticket "récent" pour cette fenêtre sans rapport avec une occurrence réelle.
    existing = where(fingerprint: fingerprint).where(last_occurred_at: AUTO_REPORT_DEDUP_WINDOW.ago..).order(last_occurred_at: :desc).first

    if existing
      # Une erreur qui revient sur un ticket classé "réglé" prouve que ça ne l'est pas —
      # sans ça le statut n'a plus aucune valeur de signal pour l'admin (l'occurrence_count
      # grimpe en silence pendant que le ticket reste marqué "Résolu"/"Ne sera pas corrigé").
      attrs = { occurrence_count: existing.occurrence_count + 1, last_occurred_at: Time.current }
      attrs[:status] = :new_report if existing.resolved? || existing.wont_fix?
      existing.update!(attrs)
      return existing
    end

    create!(
      note: automatic_note(kind: kind, error_class: error_class, path: path),
      page_url: path,
      user_agent: user_agent,
      person_id: person_id,
      reporter_role: reporter_role,
      source: :automatic,
      fingerprint: fingerprint,
      last_occurred_at: Time.current,
      js_errors: [ {
        "type" => "server_#{kind}",
        "message" => message.to_s.first(500),
        "stack" => Array(backtrace).first(10).join("\n").first(2000)
      } ]
    )
  end

  def self.normalize_path_for_fingerprint(path)
    path.to_s.gsub(/\d+/, ":id")
  end
  private_class_method :normalize_path_for_fingerprint

  def self.automatic_note(kind:, error_class:, path:)
    case kind.to_sym
    when :not_found
      "Page introuvable (404) : #{path}"
    when :job_error
      "Erreur de job (#{error_class}) : #{path.to_s.delete_prefix('job:')}"
    else
      "Erreur serveur (#{error_class}) : #{path}"
    end
  end
  private_class_method :automatic_note

  private

  def validate_screenshot
    validate_image_attachment(screenshot)
  end
end
