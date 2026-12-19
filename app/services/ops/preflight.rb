# frozen_string_literal: true

require "open3"

module Ops
  # Vérifications avant d'ouvrir la production (lot 1, S5) : `bin/rails ops:preflight` sur le serveur
  # (`bin/kamal app exec -c config/deploy.production.yml "bin/rails ops:preflight"`). Lecture seule.
  # Un point bloquant en échec = ne pas ouvrir ; un avertissement = à décider (ex. mode maintenance).
  class Preflight
    Check = Data.define(:key, :ok, :blocking, :detail) do
      def ok? = ok
      def blocking? = blocking
    end

    CHECKS = %i[
      credentials_readable mailjet_keys mail_deliveries contact_inbox litestream_replica nightly_snapshot_schedule
      rclone_remote umami_dump umami_website umami_api_key pending_migrations reference_data super_admin maintenance_mode seo_indexable
    ].freeze

    def call
      CHECKS.map { |key| send(key) }
    end

    def blocking_failures
      call.select { |check| check.blocking? && !check.ok? }
    end

    private

    def check(key, ok, blocking: true, detail: nil)
      Check.new(key: key, ok: ok ? true : false, blocking: blocking, detail: detail)
    end

    # Une RAILS_MASTER_KEY qui ne correspond pas au fichier lève à la lecture : tout le reste en dépend.
    def credentials_readable
      check(:credentials_readable, Rails.application.credentials.config.present?)
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      check(:credentials_readable, false, detail: "RAILS_MASTER_KEY does not decrypt config/credentials.yml.enc")
    end

    def mailjet_keys
      keys = %i[api_key secret_key].map { |key| credential(:mailjet, Rails.env.to_sym, key) }
      check(:mailjet_keys, keys.all?(&:present?))
    end

    def mail_deliveries
      check(:mail_deliveries, ActionMailer::Base.perform_deliveries, detail: "MAILER_DELIVERIES_ENABLED")
    end

    def contact_inbox
      check(:contact_inbox, ENV["CONTACT_EMAIL_GENERAL"].present?, detail: ENV["CONTACT_EMAIL_GENERAL"].presence)
    end

    def litestream_replica
      keys = %i[replica_bucket replica_key_id replica_access_key replica_region replica_endpoint].map { |key| credential(:litestream, Rails.env.to_sym, key) }
      check(:litestream_replica, keys.all?(&:present?))
    end

    def nightly_snapshot_schedule
      task = (Rails.application.config_for(:recurring) || {})[:nightly_snapshot] || {}
      ok = task[:class] == Backups::NightlySnapshotJob.name && task[:schedule].present?
      check(:nightly_snapshot_schedule, ok, detail: task[:schedule].presence)
    rescue RuntimeError
      check(:nightly_snapshot_schedule, false, detail: "config/recurring.yml has no #{Rails.env} section")
    end

    # Every destination of the nightly snapshot (pCloud and the association's Google Drive).
    def rclone_remote
      expected = Backups::NightlySnapshotService::RCLONE_REMOTE_NAMES
      output, status = Open3.capture2("rclone", "listremotes")
      missing = status.success? ? expected - output.lines.map { it.strip.delete_suffix(":") } : expected
      check(:rclone_remote, missing.empty?, detail: missing.any? ? "missing: #{missing.join(", ")}" : expected.join(", "))
    rescue Errno::ENOENT
      check(:rclone_remote, false, detail: "rclone is not installed")
    end

    # Umami statistics are kept from day one: the umami-backup service must be writing its dump.
    def umami_dump
      dump = Backups::NightlySnapshotService.umami_dump_path
      fresh = dump.exist? && dump.mtime >= Backups::NightlySnapshotService::UMAMI_DUMP_MAX_AGE.ago
      check(:umami_dump, fresh, detail: dump.exist? ? dump.mtime.iso8601 : "missing")
    end

    def umami_website
      check(:umami_website, credential(:umami, Rails.env.to_sym, :website_id).present?, blocking: false)
    end

    def umami_api_key
      check(:umami_api_key, credential(:umami, :api_key).present?, blocking: false)
    end

    def pending_migrations
      check(:pending_migrations, !ActiveRecord::Base.connection_pool.migration_context.needs_migration?)
    end

    def reference_data
      # Versions en vigueur seulement : des formules toutes archivées ne laissent rien à vendre.
      ok = MembershipType.opening_training.current_versions.exists? && ContributionFormula.current_versions.exists?
      check(:reference_data, ok, detail: "membership types and contribution formulas")
    end

    def super_admin
      check(:super_admin, User.not_deleted.super_admin.exists?)
    end

    def maintenance_mode
      on = ActiveModel::Type::Boolean.new.cast(ENV["MAINTENANCE_MODE"])
      check(:maintenance_mode, !on, blocking: false, detail: "MAINTENANCE_MODE")
    end

    def seo_indexable
      check(:seo_indexable, Rails.application.config.x.seo_indexable, blocking: false, detail: "SEO_INDEXABLE")
    end

    def credential(*path)
      Rails.application.credentials.dig(*path)
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      nil
    end
  end
end
