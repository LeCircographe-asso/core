# frozen_string_literal: true

# Réglages SumUp (lecteur de carte de l'accueil), lus dans les credentials :
#   sumup:
#     affiliate_key: …   # clé d'affiliation créée pour l'identifiant APP_ID ; visible dans le lien, ce n'est pas un accès au compte
module Sumup
  # Identifiant d'application à saisir dans SumUp au moment de créer la clé d'affiliation.
  APP_ID = "fr.lecircographe.site"
  PAYMENT_LINK = "sumupmerchant://pay/1.0"

  def self.affiliate_key
    Rails.application.credentials.dig(:sumup, :affiliate_key).presence
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  # Lien qui ouvre l'appli SumUp du téléphone Android avec le montant rempli (« Payment Switch »,
  # https://github.com/sumup/sumup-android-url-scheme). SumUp revient ensuite sur `callback`, avec des
  # paramètres smp-* que n'importe qui peut écrire : ils ne prouvent jamais un paiement.
  def self.payment_link(cents:, title:, reference:, callback:)
    total = format("%d.%02d", *cents.divmod(100))
    query = {
      "affiliate-key" => affiliate_key, "app-id" => APP_ID, "currency" => "EUR",
      "total" => total, "amount" => total, # « amount » : appli SumUp antérieure à la 1.88
      "title" => title, "foreign-tx-id" => reference, "callback" => callback
    }
    # %20 plutôt que « + » pour les espaces, comme dans l'exemple de SumUp.
    "#{PAYMENT_LINK}?#{URI.encode_www_form(query).gsub("+", "%20")}"
  end
end
