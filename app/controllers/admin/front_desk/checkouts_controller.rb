# frozen_string_literal: true

module Admin
  module FrontDesk
    class CheckoutsController < BaseController
      include FrontDeskVisit

      require_permission "sales.record"

      def create
        @result = ::FrontDesk::Checkout.new(recorded_by: current_user, visit: visit, **checkout_params).call

        respond_to do |format|
          format.turbo_stream { render status: (@result.success? ? :ok : :unprocessable_content) }
        end
      end

      private

      def checkout_params
        permitted = params.expect(checkout: [ :payer_id, :payment_method, :donation_payment_method, :offer_reason, :donation_euros, :request_uuid, :group_offer_id,
                                              { items: [ [ :person_id, :membership_type_id, :contribution_formula_id, :check_in, :lent_contribution_id,
                                                           :reduced_rate_reason, :reduced_rate_proof,
                                                           *People::MembershipRequirements::FIELDS ] ] } ])
        {
          payer_id: permitted[:payer_id],
          payment_method: permitted[:payment_method],
          donation_payment_method: permitted[:donation_payment_method].presence || "cash",
          offer_reason: permitted[:offer_reason],
          request_uuid: permitted[:request_uuid],
          group_offer_id: permitted[:group_offer_id],
          donation_cents: Priceable.euros_to_cents(permitted[:donation_euros]),
          items: cart_items(permitted[:items])
        }
      end

      # Les lignes arrivent indexées par personne (checkout[items][<id>][…]) : on garde les valeurs.
      def cart_items(items)
        items = items.values unless items.nil? || items.is_a?(Array)
        Array(items).map(&:to_h)
      end
    end
  end
end
