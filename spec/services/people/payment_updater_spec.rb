# frozen_string_literal: true

require 'rails_helper'

RSpec.describe People::PaymentUpdater do
  let(:person) { create(:person) }
  let(:admin_user) { create(:user, :admin) }
  let(:volunteer_user) { create(:user, :volunteer) }
  let(:payment) { create(:payment, person: person, total_cents: 2_500, status: :pending, payment_method: :cash, notes: 'Initial') }

  describe '#call' do
    context 'with valid attributes' do
      it 'updates provided attributes' do
        result = described_class.new(
          payment: payment,
          total_cents: 5_000,
          payment_method: 'card',
          status: 'success',
          notes: 'Updated',
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(true)
        payment.reload
        expect(payment.total_cents).to eq(5_000)
        expect(payment.payment_method).to eq('card')
        expect(payment.status).to eq('success')
        expect(payment.notes).to eq('Updated')
      end

      it 'allows partial update' do
        result = described_class.new(
          payment: payment,
          notes: 'Only change note',
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(true)
        expect(payment.reload.notes).to eq('Only change note')
      end

      it 'updates offer_reason for offered payment' do
        result = described_class.new(
          payment: payment,
          payment_method: 'offered',
          offer_reason: 'Solidarity',
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(true)
        expect(payment.reload.payment_method).to eq('offered')
        expect(payment.offer_reason).to eq('Solidarity')
      end

      it 'clears offer_reason when payment is no longer offered' do
        payment.update!(payment_method: :offered, offer_reason: 'Solidarity')

        result = described_class.new(
          payment: payment,
          payment_method: 'cash',
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(true)
        expect(payment.reload.payment_method).to eq('cash')
        expect(payment.offer_reason).to be_nil
      end

      it 'fires instrumentation' do
        updater = described_class.new(
          payment: payment,
          total_cents: 3_000,
          updated_by_id: admin_user.id
        )

        expect { updater.call }.to instrument('payment.updated')
      end
    end

    context 'with invalid data' do
      it 'fails when payment missing' do
        result = described_class.new(
          payment_id: nil,
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include("Données invalides")
      end

      it 'fails when updated_by missing' do
        result = described_class.new(payment: payment).call

        expect(result.success?).to be(false)
      end

      it 'fails for invalid total' do
        result = described_class.new(
          payment: payment,
          total_cents: -100,
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include("Données invalides")
      end

      it 'fails when offered payment has no reason' do
        result = described_class.new(
          payment: payment,
          payment_method: 'offered',
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include("La raison de l'offre")
      end

      it 'rejects a total_cents change that would desync from existing payment_lines' do
        membership = create(:membership, person: person)
        create(:payment_line, payment: payment, item: membership, item_type: 'Membership', amount_cents: payment.total_cents)

        result = described_class.new(
          payment: payment,
          total_cents: payment.total_cents + 1_000,
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include('doit rester égal à la somme')
        expect(payment.reload.total_cents).to eq(2_500)
      end

      it 'allows a total_cents change that still matches existing payment_lines' do
        membership = create(:membership, person: person)
        create(:payment_line, payment: payment, item: membership, item_type: 'Membership', amount_cents: payment.total_cents)

        result = described_class.new(
          payment: payment,
          total_cents: payment.total_cents,
          notes: 'Touched without changing the amount',
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(true)
      end
    end

    context 'with the rules of the day it was recorded' do
      it 'refuses to turn a payment that holds a donation into an offered one' do
        create(:payment_line, payment:, person:, item: payment, item_type: 'Donation', amount_cents: 2_500)

        result = described_class.new(payment:, payment_method: 'offered', offer_reason: 'Geste', updated_by_id: admin_user.id).call

        expect(result.message).to eq(I18n.t('services.errors.offered_with_donation'))
        expect(payment.reload).to be_cash
      end

      it 'refuses a paid method on a payment of 0 €' do
        offered = create(:payment, :offered, person:, total_cents: 0, offer_reason: 'Geste')

        result = described_class.new(payment: offered, payment_method: 'cash', updated_by_id: admin_user.id).call

        expect(result.message).to eq(I18n.t('services.errors.paid_total_must_be_positive'))
        expect(offered.reload).to be_offered
      end
    end

    context 'with permissions' do
      it 'rejects volunteer' do
        result = described_class.new(
          payment: payment,
          notes: 'Attempt',
          updated_by_id: volunteer_user.id
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.insufficient_permissions.generic"))
      end
    end

    context 'with missing records' do
      it 'fails when payment not found' do
        result = described_class.new(
          payment_id: 999_999,
          updated_by_id: admin_user.id
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.record_not_found"))
      end

      it 'fails when updater not found' do
        result = described_class.new(
          payment: payment,
          updated_by_id: 999_999
        ).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.record_not_found"))
      end
    end
  end
end
