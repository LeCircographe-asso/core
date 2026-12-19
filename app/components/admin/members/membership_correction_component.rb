# frozen_string_literal: true

module Admin
  module Members
    # Content of the « Corriger l'adhésion » modal: a mistake on the ongoing membership (type or dates).
    # Rendered again by MembershipsController with the error and the typed values, so the modal stays open.
    class MembershipCorrectionComponent < ViewComponent::Base
      DIALOG_ID = "membership-correction-modal"
      CONTENT_ID = "membership_correction"

      def initialize(person:, membership: person.current_membership, error: nil, values: {})
        @person = person
        @membership = membership
        @error = error
        @values = values.to_h.symbolize_keys
      end

      private

      attr_reader :person, :membership, :error

      def value(field)
        @values.fetch(field) { membership.public_send(field) }
      end

      def type_options
        types = People::MembershipUpdater.types_for(person, membership)
        helpers.options_for_select(types.map { |type| [ "#{type.name} (#{helpers.euros(type.price_cents, decimals: true)})", type.id ] },
                                   value(:membership_type_id).to_i)
      end

      # The sale that gave this membership: an imported one has none.
      def payment
        return @payment if defined?(@payment)

        @payment = Payment.where.not(status: :cancel).joins(:payment_lines)
                          .find_by(payment_lines: { item_type: "Membership", item_id: membership.id })
      end
    end
  end
end
