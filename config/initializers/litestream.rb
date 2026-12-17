# Use this hook to configure the litestream-ruby gem.
# All configuration options will be available as environment variables, e.g.
# config.replica_bucket becomes LITESTREAM_REPLICA_BUCKET
# This allows you to configure Litestream using Rails encrypted credentials,
# or some other mechanism where the values are only available at runtime.

Rails.application.configure do
  # Scaleway Object Storage (S3-compatible) — voir docs/operations/backup_restore.md pour la procédure
  # de création du bucket/clé côté Scaleway. Credentials sous
  # `bin/rails credentials:edit --environment production` :
  #
  #   litestream:
  #     replica_bucket: <nom-du-bucket>
  #     replica_region: fr-par
  #     replica_endpoint: https://s3.fr-par.scw.cloud
  #     replica_key_id: SCWXXXXXXXXXXXXXXXXX
  #     replica_access_key: 00000000-0000-0000-0000-000000000000
  #     dashboard_username: ...
  #     dashboard_password: ...
  # Une section par environnement (litestream.staging, litestream.production), chacune son bucket.
  litestream_credentials = Rails.application.credentials.dig(:litestream, Rails.env.to_sym) || {}

  config.litestream.replica_bucket = litestream_credentials[:replica_bucket]
  config.litestream.replica_key_id = litestream_credentials[:replica_key_id]
  config.litestream.replica_access_key = litestream_credentials[:replica_access_key]
  config.litestream.replica_region = litestream_credentials[:replica_region]
  config.litestream.replica_endpoint = litestream_credentials[:replica_endpoint]

  # Dashboard Litestream (montée par le gem) protégée par auth basique.
  config.litestream.username = litestream_credentials[:dashboard_username]
  config.litestream.password = litestream_credentials[:dashboard_password]
end
