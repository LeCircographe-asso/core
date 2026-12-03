# frozen_string_literal: true

module Imports
  # Import en arrière-plan : plus de délai de requête dépassé sur un gros fichier.
  class MemberImportJob < ApplicationJob
    queue_as :default

    def perform(import_run)
      MemberImportService.new(import_run: import_run).call
    end
  end
end
