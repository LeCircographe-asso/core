# frozen_string_literal: true

module Humanizable
  extend ActiveSupport::Concern

  # Humanization des méthodes de paiement
  def payment_method_humanized
    case payment_method
    when "cash" then "Espèces"
    when "card" then "Carte bancaire"
    when "cheque" then "Chèque"
    when "transfer" then "Virement"
    when "offered" then "Offert"
    when "unknown" then "Moyen inconnu"
    else payment_method.humanize
    end
  end

  # Humanization des statuts de paiement
  def payment_status_humanized
    case status
    when "success" then "Réussi"
    when "pending" then "En attente"
    when "cancel" then "Annulé"
    else status.humanize
    end
  end

  # Alias pour compatibilité
  def status_humanized
    payment_status_humanized
  end

  # Méthodes de classe pour les humanizations
  class_methods do
    def humanize_contribution_duration(duration)
      case duration.to_s
      when "day" then "Journée"
      when "trimester" then "Trimestriel"
      when "annual" then "Annuel"
      when "pack10" then "Carnet de 10"
      else duration.to_s.humanize
      end
    end
  end
end
