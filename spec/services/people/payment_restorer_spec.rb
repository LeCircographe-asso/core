# frozen_string_literal: true

require 'rails_helper'

RSpec.describe People::PaymentRestorer do
  let(:person) { create(:person) }
  let(:admin_user) { create(:user, :admin) }
  let(:volunteer_user) { create(:user, :volunteer) }
  let(:cancelled_payment) { create(:payment, person: person, status: :cancel, notes: 'Initial') }

  describe '#call' do
    context 'with valid attributes' do
      let(:params) do
        {
          payment: cancelled_payment,
          restored_by_id: admin_user.id,
          reason: 'Customer returned'
        }
      end

      it 'restores payment to success' do
        result = described_class.new(params).call

        expect(result.success?).to be(true)
        expect(cancelled_payment.reload.status).to eq('success')
      end

      it 'puts a payment that was waiting for its money back to pending' do
        payment = create(:payment, :pending, person: person, recorded_by: admin_user)
        People::PaymentCanceller.new(payment: payment, deleted_by_id: admin_user.id, reason: 'Test').call

        described_class.new(params.merge(payment: payment)).call

        expect(payment.reload).to be_pending
      end

      it 'uses the last cancellation, not an older one' do
        payment = create(:payment, :pending, person: person, recorded_by: admin_user)
        cancel = -> { People::PaymentCanceller.new(payment: payment, deleted_by_id: admin_user.id, reason: 'Test').call }
        restore = -> { described_class.new(params.merge(payment: payment)).call }
        cancel.call
        restore.call
        payment.reload.update!(status: :success)
        cancel.call
        restore.call

        expect(payment.reload).to be_success
      end

      it 'appends reason to notes' do
        described_class.new(params).call

        expect(cancelled_payment.reload.notes).to include('Restored: Customer returned')
      end

      it 'fires instrumentation' do
        restorer = described_class.new(params)

        expect { restorer.call }.to instrument('payment.restored')
      end
    end

    context 'with invalid data' do
      it 'fails when payment missing' do
        result = described_class.new(restored_by_id: admin_user.id, reason: 'Test').call

        expect(result.success?).to be(false)
        expect(result.message).to include("Données invalides")
      end

      it 'fails when restored_by missing' do
        result = described_class.new(payment: cancelled_payment, reason: 'Test').call

        expect(result.success?).to be(false)
      end

      it 'fails when reason missing' do
        result = described_class.new(payment: cancelled_payment, restored_by_id: admin_user.id).call

        expect(result.success?).to be(false)
      end
    end

    context 'permissions' do
      it 'rejects volunteer' do
        result = described_class.new(
          payment: cancelled_payment,
          restored_by_id: volunteer_user.id,
          reason: 'Test'
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.insufficient_permissions.generic"))
      end
    end

    context 'payment status' do
      it 'fails if payment not cancelled' do
        payment = create(:payment, person: person, status: :success)
        result = described_class.new(
          payment: payment,
          restored_by_id: admin_user.id,
          reason: 'Test'
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.payment_not_cancelled"))
      end
    end

    context 'missing records' do
      it 'fails when payment not found' do
        result = described_class.new(
          payment_id: 999_999,
          restored_by_id: admin_user.id,
          reason: 'Test'
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.record_not_found"))
      end

      it 'fails when user not found' do
        result = described_class.new(
          payment: cancelled_payment,
          restored_by_id: 999_999,
          reason: 'Test'
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.record_not_found"))
      end
    end
  end
end
