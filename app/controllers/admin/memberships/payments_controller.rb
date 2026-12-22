# frozen_string_literal: true

module Admin
  module Memberships
    # Enregistrer après coup le paiement d'une adhésion qui n'en a pas (People::MembershipPaymentRecorder).
    class PaymentsController < BaseController
      require_permission "payments.correct"

      before_action :set_membership

      def new
        @values = known_values
        prepare_page
      end

      def create
        @values = payment_params.to_h.symbolize_keys
        result = People::MembershipPaymentRecorder.new(
          membership_id: @membership.id, recorded_by_id: Current.user.id,
          amount_cents: Priceable.euros_to_cents(@values[:amount_euros]), **@values.except(:amount_euros)
        ).call
        return redirect_to(admin_payments_path(person_id: @person.id), notice: t(".success"), status: :see_other) if result.success?

        flash.now[:alert] = result.message
        prepare_page
        render :new, status: :unprocessable_content
      end

      private

      def set_membership
        @membership = Membership.find(params.expect(:membership_id))
        @person = @membership.person
        return if Membership.without_payment.exists?(@membership.id)

        redirect_to admin_payments_path(person_id: @person.id), alert: t("services.errors.membership_already_paid"), status: :see_other
      end

      def prepare_page
        @file_row = file_row
        add_person_context_breadcrumbs(@person, t("admin.memberships.payments.new.title"))
      end

      # Ce que le fichier dit déjà est prérempli ; ce qu'il ne dit pas reste vide, jamais deviné.
      def known_values
        paid_on = [ @membership.created_at.to_date, Date.current ].min
        cents = file_row&.amount_cents.to_i
        { amount_euros: (helpers.number_with_precision(cents / 100.0, precision: 2, separator: ",") if cents.positive?),
          payment_method: file_row&.payment_method, paid_on: }
      end

      # La ligne du fichier d'où vient l'adhésion : l'import date l'adhésion du paiement.
      def file_row
        return @file_row if defined?(@file_row)

        @file_row = ImportRow.where(person_id: @person.id).order(:id).map { |row| Imports::MemberRow.new(row.data) }
                             .find { |row| row.payment_date_given? && row.payment_date == @membership.created_at.to_date }
      end

      def payment_params
        params.expect(payment: %i[amount_euros payment_method paid_on offer_reason notes])
      end
    end
  end
end
