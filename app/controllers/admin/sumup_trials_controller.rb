# frozen_string_literal: true

module Admin
  # Essai (issue #859) : ouvrir l'appli SumUp depuis le téléphone Android de l'accueil, pour 1 €.
  # N'enregistre aucun paiement. À retirer une fois l'essai conclu.
  class SumupTrialsController < BaseController
    require_permission "sumup_trial.run"

    AMOUNT_CENTS = 100
    FAILURE_CAUSES = %w[transaction-failed geolocation-required invalid-param invalid-token].freeze

    def show
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t(".title"), nil

      returned? ? read_answer : prepare_payment
    end

    private

    def returned? = params.key?("smp-status")

    # SumUp refuse une référence déjà utilisée : une nouvelle à chaque affichage.
    def prepare_payment
      return unless Sumup.affiliate_key

      reference = session[:sumup_trial_reference] = "essai-#{SecureRandom.uuid}"
      @payment_link = Sumup.payment_link(cents: AMOUNT_CENTS, title: t(".payment_title"), reference:, callback: admin_sumup_trial_url)
    end

    def read_answer
      @outcome = { "success" => :success, "failed" => :failed }.fetch(answer("smp-status"), :unknown)
      @failure_cause = answer("smp-failure-cause") if FAILURE_CAUSES.include?(answer("smp-failure-cause"))
      @details = {
        sent_reference: session[:sumup_trial_reference], returned_reference: answer("foreign-tx-id"),
        transaction_code: answer("smp-tx-code"), message: answer("smp-message")
      }
    end

    def answer(name) = params[name].to_s.first(200)
  end
end
