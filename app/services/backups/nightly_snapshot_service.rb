# frozen_string_literal: true

require "open3"
require "tmpdir"

module Backups
  # Deuxième backup indépendant de Litestream (qui ne couvre que production.sqlite3
  # vers Scaleway) : copie sûre de la base principale + fichiers Active Storage,
  # poussée vers pCloud via rclone, chiffrée côté client (remote `pcloud-crypt`,
  # cf. docs/operations/backup_restore.md) — pCloud lui-même ne peut pas lire le contenu.
  # Couvre ce que Litestream ne couvre pas (fichiers uploadés) et sert de filet
  # si Scaleway/Litestream a un problème.
  class NightlySnapshotService
    include ActiveModel::Model

    Result = Struct.new(:success?, :remote_path, :errors, :message, keyword_init: true)

    RETENTION_DAYS = 14
    # Scheduled in production only (config/recurring.yml); staging runs it by hand to
    # rehearse the backup, into its own folder.
    RCLONE_REMOTE_NAME = "pcloud-crypt"
    RCLONE_REMOTES = {
      "production" => "#{RCLONE_REMOTE_NAME}:production",
      "staging" => "#{RCLONE_REMOTE_NAME}:staging-test"
    }.freeze

    def call
      return failure("Only runs in production or staging") unless RCLONE_REMOTES.key?(Rails.env)

      remote_path = nil

      Dir.mktmpdir("circographe-snapshot") do |tmp_dir|
        staging_dir = build_staging_dir(tmp_dir)
        archive_path = build_archive(tmp_dir, staging_dir)
        remote_path = upload(archive_path)
      end

      prune_old_snapshots
      sync_originals

      ActiveSupport::Notifications.instrument("backups.nightly_snapshot_uploaded", remote_path: remote_path)
      success(remote_path: remote_path, message: "Snapshot uploaded to #{remote_path}")
    rescue StandardError => e
      failure("Snapshot failed: #{e.message}")
    end

    private

    def build_staging_dir(tmp_dir)
      staging_dir = File.join(tmp_dir, "snapshot")
      FileUtils.mkdir_p(staging_dir)

      safe_copy_database(File.join(staging_dir, "production.sqlite3"))
      copy_active_storage_files(staging_dir)

      staging_dir
    end

    # `.backup` fait une copie cohérente d'une base SQLite live (contrairement à `cp`,
    # qui peut copier un fichier en cours d'écriture WAL et produire une copie corrompue).
    def safe_copy_database(destination)
      db_path = Rails.root.join(ActiveRecord::Base.connection_db_config.database)
      run!("sqlite3", db_path.to_s, ".backup #{destination}")
    end

    def copy_active_storage_files(staging_dir)
      Dir.glob(Rails.root.join("storage/*")).each do |entry|
        next if File.basename(entry).include?(".sqlite3")

        FileUtils.cp_r(entry, staging_dir)
      end
    end

    def build_archive(tmp_dir, staging_dir)
      archive_path = File.join(tmp_dir, "#{Date.current.iso8601}.tar.gz")
      run!("tar", "-czf", archive_path, "-C", tmp_dir, File.basename(staging_dir))
      archive_path
    end

    def upload(archive_path)
      remote_path = "#{rclone_remote}/#{Date.current.iso8601}.tar.gz"
      run!("rclone", "copyto", archive_path, remote_path)
      remote_path
    end

    def prune_old_snapshots
      cutoff = Date.current - RETENTION_DAYS

      list_output = run!("rclone", "lsf", "--files-only", rclone_remote)
      list_output.each_line(chomp: true) do |filename|
        next unless filename.match?(/\A\d{4}-\d{2}-\d{2}\.tar\.gz\z/)

        date = Date.iso8601(filename.delete_suffix(".tar.gz"))
        run!("rclone", "deletefile", "#{rclone_remote}/#{filename}") if date < cutoff
      end
    end

    def rclone_remote
      RCLONE_REMOTES.fetch(Rails.env)
    end

    # HD originals (GalleryPhoto#original) live in the archive bucket, not in the volume:
    # synced incrementally instead of being re-archived every night. Deleted originals are
    # kept RETENTION_DAYS (human error), then purged (GDPR erasure).
    def sync_originals
      bucket = archive_credentials[:bucket]
      return if bucket.blank? && !Rails.env.production?

      run!("rclone", "sync", "archive:#{bucket}", "#{rclone_remote}/originals",
           "--backup-dir", "#{deleted_originals_remote}/#{Date.current.iso8601}", env: archive_remote_env)
      prune_deleted_originals
    end

    def deleted_originals_remote
      "#{rclone_remote}/originals-deleted"
    end

    # Dated folders, not --min-age: moved files keep their upload date as modtime.
    def prune_deleted_originals
      cutoff = Date.current - RETENTION_DAYS
      run!("rclone", "mkdir", deleted_originals_remote) # lsf fails on a missing folder (first runs)

      run!("rclone", "lsf", "--dirs-only", deleted_originals_remote).each_line(chomp: true) do |dirname|
        next unless dirname.match?(%r{\A\d{4}-\d{2}-\d{2}/\z})

        date = Date.iso8601(dirname.delete_suffix("/"))
        run!("rclone", "purge", "#{deleted_originals_remote}/#{date.iso8601}") if date < cutoff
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

    def success(remote_path:, message:)
      Result.new(success?: true, remote_path: remote_path, errors: [], message: message)
    end

    def failure(message)
      Result.new(success?: false, remote_path: nil, errors: [ message ], message: message)
    end
  end
end
