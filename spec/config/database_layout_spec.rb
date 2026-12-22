# frozen_string_literal: true

require "rails_helper"

# Régression : en structure plate (`production_cache:` au premier niveau de database.yml), Rails traite
# ces clés comme des environnements distincts. `production` n'avait alors que `primary`, alors que
# production.rb / cache.yml / cable.yml exigent les bases `queue`, `cache` et `cable` : l'app ne
# démarrait pas en production, sans qu'aucun test ni staging (qui n'utilisait pas Solid*) ne le voie.
# Staging partage désormais exactement la même structure pour répéter le vrai boot de la production.
RSpec.describe "config/database.yml layout of staging and production" do
  solid_databases = %w[cache queue cable].freeze

  def configs_for(env_name) = ActiveRecord::Base.configurations.configs_for(env_name: env_name)

  def yaml_for(file, env_name)
    YAML.safe_load(ERB.new(Rails.root.join("config", file).read).result, aliases: true).fetch(env_name)
  end

  %w[production staging].each do |env_name|
    context "in #{env_name}" do
      it "declares primary, cache, queue and cable databases" do
        expect(configs_for(env_name).map(&:name)).to match_array(%w[primary cache queue cable])
      end

      it "gives every Solid database its own file and schema, in step with its migrations" do
        solid_databases.each do |name|
          config = configs_for(env_name).find { |c| c.name == name }

          expect(config.database).to eq("storage/#{env_name}_#{name}.sqlite3")
          expect(Rails.root.join("db/#{name}_schema.rb")).to exist

          migrations = Dir.children(Rails.root.join(config.migrations_paths)).grep(/\A\d+/)
          schema_version = Rails.root.join("db/#{name}_schema.rb").read[/version: ([\d_]+)/, 1].delete("_").to_i
          expect(schema_version).to eq(migrations.map(&:to_i).max || 1)
        end
      end

      it "points Solid Cable at the cable database" do
        expect(yaml_for("cable.yml", env_name).dig("connects_to", "database", "writing")).to eq("cable")
      end

      it "points Solid Cache at the cache database" do
        expect(yaml_for("cache.yml", env_name)["database"]).to eq("cache")
      end

      it "runs jobs and cache on Solid*, like the other one" do
        source = Rails.root.join("config/environments/#{env_name}.rb").read

        expect(source).to include("config.cache_store = :solid_cache_store")
        expect(source).to include("config.active_job.queue_adapter = :solid_queue")
        expect(source).to include("config.solid_queue.connects_to = { database: { writing: :queue } }")
      end
    end
  end

  # Litestream itself replaces ${RAILS_ENV} in config/litestream.yml.
  %w[production staging].each do |env|
    it "keeps the replicated #{env} primary database at the path Litestream watches" do
      primary = configs_for(env).find { |config| config.name == "primary" }
      litestream = YAML.safe_load(Rails.root.join("config/litestream.yml").read.gsub("${RAILS_ENV}", env))["dbs"]

      expect(litestream.pluck("path")).to eq([ primary.database ])
      expect(litestream.first["replicas"].pluck("path")).to eq([ primary.database ])
    end
  end
end
