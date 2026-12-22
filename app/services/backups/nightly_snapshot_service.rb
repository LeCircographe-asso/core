# frozen_string_literal: true

require "open3"
require "tmpdir"

module Backups
  # Deuxième backup indépendant de Litestream (qui ne couvre que production.sqlite3
  # vers Scaleway) : copie sûre de la base principale + fichiers Active Storage + dump
  # Umami, poussée via rclone vers deux destinations (pCloud et le Google Drive de
  # l'asso), chacune chiffrée côté client par un remote `crypt` : ni pCloud ni Google
  # ne peuvent lire le contenu (cf. docs/operations/backup_restore.md).
  # Une destination en panne n'empêche pas l'autre de recevoir sa copie ; tout échec,
  # même partiel, rend le résultat en échec pour que le job le fasse remonter.
  class NightlySnapshotService
    include ActiveModel::Model

    Result = Struct.new(:success?, :remote_paths, :errors, :message, keyword_init: true)

    RETENTION_DAYS = 14
    # rclone remotes (sections of rclone.conf on the server), each a `crypt` remote
    # stacked on its storage. Both must exist: a missing one fails every night.
    RCLONE_REMOTE_NAMES = %w[pcloud-crypt gdrive-crypt].freeze
    # Scheduled in production and staging (config/recurring.yml), one folder each.
    FOLDERS = {
      "production" => "production",
      "staging" => "staging-test"
    }.freeze
    # Written every 6 h by the umami-backup service (docker/analytics/docker-compose.yml)
    # into a host folder mounted read-only here (config/deploy.*.yml).
    UMAMI_DUMP_PATH = "backups/umami/umami.sql.gz"
    UMAMI_DUMP_MAX_AGE = 1.day

    def self.umami_dump_path
      Rails.root.join(UMAMI_DUMP_PATH)
    end

    def self.remote_paths
      RCLONE_REMOTE_NAMES.map { |name| "#{name}:#{FOLDERS.fetch(Rails.env)}" }
    end

    def call
      return failure([ "Only runs in production or staging" ]) unless FOLDERS.key?(Rails.env)

      errors = []
      uploaded = []

      Dir.mktmpdir("circographe-snapshot") do |tmp_dir|
        staging_dir = build_staging_dir(tmp_dir, errors)
        archive_path = build_archive(tmp_dir, staging_dir)

        self.class.remote_paths.each do |remote|
          uploaded << upload(archive_path, remote)
          prune_old_snapshots(remote)
          sync_originals(remote)
        rescue StandardError => e
          errors << "#{remote}: #{e.message}"
        end
      end

      ActiveSupport::Notifications.instrument("backups.nightly_snapshot_uploaded", remote_paths: uploaded)
      errors.empty? ? success(uploaded) : failure(errors, remote_paths: uploaded)
    rescue StandardError => e
      failure([ "Snapshot failed: #{e.message}" ])
    end

    private

    def build_staging_dir(tmp_dir, errors)
      staging_dir = File.join(tmp_dir, "snapshot")
      FileUtils.mkdir_p(staging_dir)

      database_copy = File.join(staging_dir, "production.sqlite3")
      safe_copy_database(database_copy)
      check_integrity(database_copy, errors)
      copy_active_storage_files(staging_dir)
      copy_umami_dump(staging_dir, errors)

      staging_dir
    end

    # `.backup` fait une copie cohérente d'une base SQLite live (contrairement à `cp`,
    # qui peut copier un fichier en cours d'écriture WAL et produire une copie corrompue).
    def safe_copy_database(destination)
      db_path = Rails.root.join(ActiveRecord::Base.connection_db_config.database)
      run!("sqlite3", db_path.to_s, ".backup #{destination}")
    end

    # A damaged copy is still uploaded (it may be partly recoverable, and older snapshots
    # stay), but the night is reported as failed.
    def check_integrity(database_copy, errors)
      output = run!("sqlite3", database_copy, "PRAGMA integrity_check;").strip
      errors << "Database integrity check: #{output.truncate(200)}" unless output == "ok"
    end

    def copy_active_storage_files(staging_dir)
      Dir.glob(Rails.root.join("storage/*")).each do |entry|
        next if File.basename(entry).include?(".sqlite3")

        FileUtils.cp_r(entry, staging_dir)
      end
    end

    def copy_umami_dump(staging_dir, errors)
      dump = self.class.umami_dump_path
      unless dump.exist?
        errors << "Umami dump missing (#{UMAMI_DUMP_PATH})"
        return
      end

      errors << "Umami dump older than #{UMAMI_DUMP_MAX_AGE.inspect}" if dump.mtime < UMAMI_DUMP_MAX_AGE.ago
      FileUtils.cp(dump, File.join(staging_dir, "umami.sql.gz"))
    end

    def build_archive(tmp_dir, staging_dir)
      archive_path = File.join(tmp_dir, "#{Date.current.iso8601}.tar.gz")
      run!("tar", "-czf", archive_path, "-C", tmp_dir, File.basename(staging_dir))
      archive_path
    end

    def upload(archive_path, remote)
      remote_path = "#{remote}/#{Date.current.iso8601}.tar.gz"
      run!("rclone", "copyto", archive_path, remote_path)
      remote_path
    end

    def prune_old_snapshots(remote)
      cutoff = Date.current - RETENTION_DAYS

      list_output = run!("rclone", "lsf", "--files-only", remote)
      list_output.each_line(chomp: true) do |filename|
        next unless filename.match?(/\A\d{4}-\d{2}-\d{2}\.tar\.gz\z/)

        date = Date.iso8601(filename.delete_suffix(".tar.gz"))
        run!("rclone", "deletefile", "#{remote}/#{filename}") if date < cutoff
      end
    end

    # HD originals (GalleryPhoto#original) live in the archive bucket, not in the volume:
    # synced incrementally instead of being re-archived every night. Deleted originals are
    # kept RETENTION_DAYS (human error), then purged (GDPR erasure).
    def sync_originals(remote)
      bucket = archive_credentials[:bucket]
      return if bucket.blank? && !Rails.env.production?

      run!("rclone", "sync", "archive:#{bucket}", "#{remote}/originals",
           "--backup-dir", "#{remote}/originals-deleted/#{Date.current.iso8601}", env: archive_remote_env)
      prune_deleted_originals(remote)
    end

    # Dated folders, not --min-age: moved files keep their upload date as modtime.
    def prune_deleted_originals(remote)
      deleted_originals = "#{remote}/originals-deleted"
      cutoff = Date.current - RETENTION_DAYS
      run!("rclone", "mkdir", deleted_originals) # lsf fails on a missing folder (first runs)

      run!("rclone", "lsf", "--dirs-only", deleted_originals).each_line(chomp: true) do |dirname|
        next unless dirname.match?(%r{\A\d{4}-\d{2}-\d{2}/\z})

        date = Date.iso8601(dirname.delete_suffix("/"))
        run!("rclone", "purge", "#{deleted_originals}/#{date.iso8601}") if date < cutoff
      end
    end

    # On-the-fly rclone remote built from Rails credentials: a single source of truth
    # for the archive bucket keys (no copy in rclone.conf).
    def archive_remote_env
      archive = archive_credentials
      {
        "RCLONE_CONFIG_ARCHIVE_TYPE" => "s3",
        "RCLONE_CONFIG_ARCHIVE_PROVIDER" => "Other",
        "RCLONE_CONFIG_ARCHIVE_ENDPOINT" => archive[:endpoint].to_s,
        "RCLONE_CONFIG_ARCHIVE_REGION" => archive[:region].to_s,
        "RCLONE_CONFIG_ARCHIVE_ACCESS_KEY_ID" => archive[:access_key_id].to_s,
        "RCLONE_CONFIG_ARCHIVE_SECRET_ACCESS_KEY" => archive[:secret_access_key].to_s
      }
    end

    # Same file for staging and production: one section per environment.
    def archive_credentials
      Rails.application.credentials.dig(:archive, Rails.env.to_sym) || {}
    end

    def run!(*command, env: {})
      output, status = Open3.capture2e(env, *command)
      raise "#{command.first} failed: #{output}" unless status.success?

      output
    end

    def success(remote_paths)
      Result.new(success?: true, remote_paths: remote_paths, errors: [],
                 message: "Snapshot uploaded to #{remote_paths.to_sentence}")
    end

    def failure(errors, remote_paths: [])
      Result.new(success?: false, remote_paths: remote_paths, errors: errors, message: errors.join(" | "))
    end
  end
end
