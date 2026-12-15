# frozen_string_literal: true

# Rend les Pack 10 suspendus dont la formule plus longue est terminée. La règle passe par un job : rien
# d'autre ne se déclenche quand une date de fin est dépassée.
class SuspendedPacksReturnJob < ApplicationJob
  queue_as :default

  def perform
    returned = Contribution.suspended_packs_to_return.to_a.each(&:reactivate!)
    Rails.logger.info("[SuspendedPacksReturnJob] #{returned.size} packs returned")
  end
end
