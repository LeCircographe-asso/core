# frozen_string_literal: true

# Efface ce qui a plus de DataRetention::PERIOD (1 an) : messages de contact traités, rapports de
# bug clos, fichiers d'import.
class RetentionPurgeJob < ApplicationJob
  queue_as :default

  def perform
    Rails.logger.info("[RetentionPurgeJob] #{DataRetention.purge_expired!.inspect}")
  end
end
