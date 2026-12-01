# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Payment, type: :model do
  describe 'validations' do
    it 'can be created' do
      person = build_stubbed(:person)
      user = build_stubbed(:user)
      payment = Payment.new(person: person, recorded_by: user, total_cents: 1500, status: :pending)
      expect(payment).to be_present
    end

    it 'requires a person' do
      user = build_stubbed(:user)
      payment = Payment.new(recorded_by: user, total_cents: 1500, status: :pending)
      expect(payment).not_to be_valid
      expect(payment.errors[:person]).to include(I18n.t('errors.messages.required'))
    end

    it 'requires a recorded_by user' do
      person = build_stubbed(:person)
      payment = Payment.new(person: person, total_cents: 1500, status: :pending)
      expect(payment).not_to be_valid
      expect(payment.errors[:recorded_by]).to include(I18n.t('errors.messages.required'))
    end

    it 'has valid status values' do
      payment = Payment.new(status: :success)
      expect(payment.status).to eq('success')
    end

    it 'has valid payment_method values' do
      payment = Payment.new(payment_method: :card)
      expect(payment.payment_method).to eq('card')
    end

    it 'requires offer_reason for offered payments' do
      payment = build(:payment, payment_method: :offered, offer_reason: nil)

      expect(payment).not_to be_valid
      expect(payment.errors[:offer_reason]).to include(I18n.t("errors.messages.blank"))
    end
  end

  describe 'associations' do
    it 'belongs to a person' do
      person = build_stubbed(:person)
      payment = described_class.new(person: person)
      expect(payment.person).to eq(person)
    end

    it 'belongs to a recorded_by user' do
      user = build_stubbed(:user)
      payment = described_class.new(recorded_by: user)
      expect(payment.recorded_by).to eq(user)
    end

    it 'has many payment_lines' do
      payment = create(:payment)
      payment_line1 = create(:payment_line, payment: payment)
      payment_line2 = create(:payment_line, payment: payment)

      expect(payment.payment_lines).to include(payment_line1, payment_line2)
    end

    it 'has many payment_audit_logs' do
      payment = create(:payment)
      audit_log = create(:payment_audit_log, payment: payment)

      expect(payment.payment_audit_logs).to include(audit_log)
    end
  end

  describe 'scopes' do
    let!(:success_payment) { create(:payment, status: :success) }
    let!(:pending_payment) { create(:payment, status: :pending) }
    let!(:cancel_payment) { create(:payment, status: :cancel) }

    it 'finds active payments' do
      expect(Payment.active).to include(success_payment, pending_payment)
      expect(Payment.active).not_to include(cancel_payment)
    end
  end

  describe 'callbacks' do
    it 'generates uuid before create' do
      payment = build(:payment)
      expect(payment.uuid).to be_nil

      payment.save!

      expect(payment.uuid).to be_present
      expect(payment.uuid).to match(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/)
    end

    # Le log de création (action "create") n'est plus posé par un callback modèle :
    # People::PaymentRecorder le crée explicitement une fois les payment_lines
    # persistées (voir spec/services/people/payment_recorder_spec.rb), pour pouvoir
    # y inclure le détail des lignes/bénéficiaires. Un `Payment.save!` isolé,
    # hors service, ne produit donc plus de log de création.
    it 'does not log on a bare save (creation logging moved to PaymentRecorder)' do
      payment = build(:payment)

      expect do
        payment.save!
      end.not_to change(PaymentAuditLog, :count)
    end

    it 'logs status changes after update' do
      payment = create(:payment, status: :pending)
      payment.save! # Ensure it's persisted with pending status

      # Mock the audit log creation to verify it's called
      expect(PaymentAuditLog).to receive(:log).with(payment, payment.recorded_by, 'status_change', anything)

      payment.update!(status: :success)
    end

    it 'invalidates cache on status change' do
      payment = create(:payment, status: :pending)

      # Set cache first
      Rails.cache.write('total_successful_payments', 1000)
      Rails.cache.write('total_donations', 500)

      payment.update!(status: :success)

      expect(Rails.cache.read('total_successful_payments')).to be_nil
      expect(Rails.cache.read('total_donations')).to be_nil
    end
  end

  describe 'class methods' do
    describe '.total_successful_amount' do
      before do
        # Clear cache before test
        Rails.cache.clear
      end

      let!(:success_payment1) { create(:payment, status: :success, total_cents: 1500) }
      let!(:success_payment2) { create(:payment, status: :success, total_cents: 2500) }
      let!(:pending_payment) { create(:payment, status: :pending, total_cents: 1000) }

      it 'returns total amount of successful payments' do
        expect(Payment.total_successful_amount).to eq(4000) # 1500 + 2500
      end

      it 'caches the result' do
        expect(Rails.cache).to receive(:fetch).with('total_successful_payments', expires_in: 1.hour).and_call_original
        Payment.total_successful_amount
      end
    end

    describe '.total_donations' do
      before { Rails.cache.clear }

      it 'returns 0 when there are no donation payment lines' do
        expect(PaymentLine.where(item_type: 'Donation')).to be_empty
        expect(Payment.total_donations).to eq(0)
      end

      it 'caches the result' do
        expect(Rails.cache).to receive(:fetch).with('total_donations', expires_in: 1.hour).and_call_original
        Payment.total_donations
      end
    end
  end

  describe '#payment_type' do
    let(:payment) { create(:payment) }

    it "returns 'Adhésion' when payment has membership lines" do
      membership = create(:membership, person: payment.person)
      create(:payment_line, payment: payment, item: membership, item_type: 'Membership')

      expect(payment.payment_type).to eq('Adhésion')
    end

    it "returns 'Cotisation' when payment has contribution formula lines" do
      contribution_formula = create(:contribution_formula)
      create(:payment_line, payment: payment, item: contribution_formula, item_type: 'ContributionFormula')

      expect(payment.payment_type).to eq('Cotisation')
    end

    it 'returns item description when payment has other lines' do
      membership_type = create(:membership_type, name: 'Adhésion Cirque')
      create(:payment_line, payment: payment, item: membership_type, item_type: 'MembershipType')

      expect(payment.payment_type).to eq('Adhésion Cirque')
    end

    it "returns 'Autre' when payment has no lines" do
      expect(payment.payment_type).to eq('Autre')
    end
  end

  describe '#price_euros (from Priceable)' do
    it 'converts cents to euros' do
      payment = Payment.new(total_cents: 1500)
      expect(payment.price_euros).to eq(15.0)
    end
  end

  describe '#price_euros= (from Priceable)' do
    it 'converts euros to cents' do
      payment = Payment.new
      payment.price_euros = 15.50
      expect(payment.total_cents).to eq(1550)
    end

    it 'keeps every cent of a submitted amount' do
      payment = Payment.new
      payment.price_euros = '19.99'
      expect(payment.total_cents).to eq(1999)
    end
  end

  describe 'Priceable.euros_to_cents' do
    {
      '19.99' => 1999,
      '19,99' => 1999,
      '0.29' => 29,
      '10' => 1000,
      '1 234,50 €' => 123_450,
      "1 234,50" => 123_450,
      '25 EUR' => 2500,
      '€19.99' => 1999,
      19.99 => 1999
    }.each do |input, cents|
      it "converts #{input.inspect} to #{cents} cents" do
        expect(Priceable.euros_to_cents(input)).to eq(cents)
      end
    end

    [ nil, '', 'abc', 'abc19.99', '19.99 especes', '1.234,50' ].each do |input|
      it "returns 0 for #{input.inspect}" do
        expect(Priceable.euros_to_cents(input)).to eq(0)
      end
    end

    it 'never loses a cent on two-decimal amounts' do
      mismatches = (0..10_000).reject { |cents| Priceable.euros_to_cents(format('%.2f', cents / 100.0)) == cents }
      expect(mismatches).to be_empty
    end
  end

  describe '#payment_method_humanized' do
    it 'returns humanized payment method' do
      payment = Payment.new(payment_method: :cash)
      expect(payment.payment_method_humanized).to eq('Espèces')
    end

    it 'returns humanized payment method for card' do
      payment = Payment.new(payment_method: :card)
      expect(payment.payment_method_humanized).to eq('Carte bancaire')
    end

    it 'returns humanized payment method for cheque' do
      payment = Payment.new(payment_method: :cheque)
      expect(payment.payment_method_humanized).to eq('Chèque')
    end

    it 'returns humanized payment method for transfer' do
      payment = Payment.new(payment_method: :transfer)
      expect(payment.payment_method_humanized).to eq('Virement')
    end

    it 'returns humanized payment method for offered' do
      payment = Payment.new(payment_method: :offered)
      expect(payment.payment_method_humanized).to eq('Offert')
    end
  end

  describe '#is_offered?' do
    it 'returns true for offered payment method' do
      payment = Payment.new(payment_method: :offered)
      expect(payment.is_offered?).to be true
    end

    it 'returns false for other payment methods' do
      payment = Payment.new(payment_method: :cash)
      expect(payment.is_offered?).to be false
    end
  end

  describe '#is_paid?' do
    it 'returns true for success status' do
      payment = Payment.new(status: :success)
      expect(payment.is_paid?).to be true
    end

    it 'returns false for other statuses' do
      payment = Payment.new(status: :pending)
      expect(payment.is_paid?).to be false
    end
  end

  describe '#can_be_cancelled?' do
    it 'returns true for recent pending payment' do
      payment = build_stubbed(:payment, status: :pending, created_at: 1.hour.ago)
      expect(payment.can_be_cancelled?).to be true
    end

    it 'returns false for old payment' do
      payment = build_stubbed(:payment, status: :pending, created_at: 25.hours.ago)
      expect(payment.can_be_cancelled?).to be false
    end

    it 'returns false for cancelled payment' do
      payment = build_stubbed(:payment, status: :cancel, created_at: 1.hour.ago)
      expect(payment.can_be_cancelled?).to be false
    end
  end

  describe '#membership_related?' do
    let(:payment) { create(:payment) }

    it 'returns true when payment has membership lines' do
      membership = create(:membership, person: payment.person)
      create(:payment_line, payment: payment, item: membership, item_type: 'Membership')

      expect(payment.membership_related?).to be true
    end

    it 'returns false when payment has no membership lines' do
      contribution_formula = create(:contribution_formula)
      create(:payment_line, payment: payment, item: contribution_formula, item_type: 'ContributionFormula')

      expect(payment.membership_related?).to be false
    end
  end

  describe '#carnet_related?' do
    let(:payment) { create(:payment) }

    it 'returns true when payment has pack contribution formula lines' do
      contribution_formula = create(:contribution_formula, :pack10)
      create(:payment_line, payment: payment, item: contribution_formula, item_type: 'ContributionFormula')

      expect(payment.carnet_related?).to be true
    end

    it 'returns false when payment has no pack contribution formula lines' do
      contribution_formula = create(:contribution_formula, :annual)
      create(:payment_line, payment: payment, item: contribution_formula, item_type: 'ContributionFormula')

      expect(payment.carnet_related?).to be false
    end
  end

  describe '#handle_user_deletion' do
    it 'cancels payment and logs deletion' do
      payment = create(:payment, status: :success)

      expect do
        payment.handle_user_deletion
      end.to change(PaymentAuditLog, :count).by(1)

      expect(payment.reload.status).to eq('cancel')

      audit_log = PaymentAuditLog.last
      expect(audit_log.payment).to eq(payment)
      expect(audit_log.action).to eq('user_deleted')
    end

    it 'invalidates cache' do
      payment = create(:payment, status: :success)

      Rails.cache.write('total_successful_payments', 1000)
      Rails.cache.write('total_donations', 500)

      payment.handle_user_deletion

      expect(Rails.cache.read('total_successful_payments')).to be_nil
      expect(Rails.cache.read('total_donations')).to be_nil
    end
  end

  describe '#can_cancel?' do
    it 'returns true for non-cancelled payment' do
      payment = build_stubbed(:payment, status: :success)
      expect(payment.can_cancel?).to be true
    end

    it 'returns false for cancelled payment' do
      payment = build_stubbed(:payment, status: :cancel)
      expect(payment.can_cancel?).to be false
    end
  end

  describe '#destroy' do
    it 'blocks hard deletion and points callers to the canceller service' do
      payment = create(:payment)

      Rails.cache.write('total_successful_payments', 1000)
      Rails.cache.write('total_donations', 500)

      expect(payment.destroy).to be false
      expect(payment.errors[:base]).to include('Hard delete is forbidden; use People::PaymentCanceller')
      expect(payment.reload).to be_present

      expect(Rails.cache.read('total_successful_payments')).to eq(1000)
      expect(Rails.cache.read('total_donations')).to eq(500)
    end
  end

  describe '#hard_delete!' do
    it 'keeps the explicit escape hatch for technical hard deletion' do
      payment = create(:payment)

      Rails.cache.write('total_successful_payments', 1000)
      Rails.cache.write('total_donations', 500)

      expect(PaymentAuditLog).to receive(:log).with(payment, payment.recorded_by, 'delete')

      expect do
        payment.hard_delete!
      end.to change(described_class, :count).by(-1)

      expect(Rails.cache.read('total_successful_payments')).to be_nil
      expect(Rails.cache.read('total_donations')).to be_nil
    end
  end

  describe '#anonymize!' do
    include ActiveSupport::Testing::TimeHelpers

    it 'marks the payment as anonymized while keeping the person link required by the DB' do
      payment = create(:payment)
      original_person_id = payment.person_id

      expect do
        payment.anonymize!
      end.to change { payment.reload.anonymized_at.present? }.from(false).to(true)

      expect(payment.person_id).to eq(original_person_id)
      expect(payment.original_person_identifier).to be_present
      expect(payment.person_id).to be_present
    end

    it 'is idempotent once anonymized' do
      payment = create(:payment)
      payment.anonymize!

      first_timestamp = payment.anonymized_at
      first_identifier = payment.original_person_identifier

      travel 1.second do
        payment.anonymize!
      end

      payment.reload

      expect(payment.anonymized_at).to eq(first_timestamp)
      expect(payment.original_person_identifier).to eq(first_identifier)
    end

    it 'does not alter financial ownership fields beyond the anonymization marker' do
      payment = create(:payment, notes: "Conserver", status: :success)
      original_person_id = payment.person_id
      original_recorded_by_id = payment.recorded_by_id
      original_total_cents = payment.total_cents

      payment.anonymize!
      payment.reload

      expect(payment.person_id).to eq(original_person_id)
      expect(payment.recorded_by_id).to eq(original_recorded_by_id)
      expect(payment.total_cents).to eq(original_total_cents)
      expect(payment.notes).to eq("Conserver")
      expect(payment.status).to eq("success")
    end
  end

  describe 'date scopes (using created_at via Dateable)' do
    include ActiveSupport::Testing::TimeHelpers

    around do |example|
      travel_to(Time.zone.local(2026, 4, 29, 12, 0, 0)) { example.run }
    end

    let!(:today_payment) { create(:payment, created_at: Date.current.beginning_of_day + 12.hours) }
    let!(:this_week_payment) { create(:payment, created_at: Date.current.beginning_of_week.beginning_of_day + 12.hours) }
    let!(:last_week_payment) do
      create(:payment, created_at: (Date.current.beginning_of_week - 1.day).beginning_of_day + 12.hours)
    end

    describe '.today' do
      it 'returns only payments created today' do
        expect(Payment.today).to include(today_payment)
        expect(Payment.today).not_to include(this_week_payment, last_week_payment)
      end
    end

    describe '.this_week' do
      it 'returns payments created this week' do
        this_week = Payment.this_week
        expect(this_week).to include(today_payment, this_week_payment)
        expect(this_week).not_to include(last_week_payment)
      end
    end

    describe '.this_month' do
      it 'returns payments created this month' do
        this_month = Payment.this_month
        expect(this_month).to include(today_payment, this_week_payment)
        # last_week_payment should be included if it's in the same month
        if last_week_payment.created_at.to_date.month == Date.current.month
          expect(this_month).to include(last_week_payment)
        else
          expect(this_month).not_to include(last_week_payment)
        end
      end
    end
  end

  describe 'Dateable instance methods' do
    let(:payment) { build_stubbed(:payment, created_at: Date.current.beginning_of_day + 14.hours) }

    describe '#today?' do
      it 'returns true for payment created today' do
        expect(payment.today?(:created_at)).to be true
      end

      it 'returns false for payment created yesterday' do
        old_payment = build_stubbed(:payment, created_at: Date.yesterday.beginning_of_day + 14.hours)
        expect(old_payment.today?(:created_at)).to be false
      end
    end

    describe '#this_week?' do
      it 'returns true for payment created this week' do
        expect(payment.this_week?(:created_at)).to be true
      end
    end

    describe '#this_month?' do
      it 'returns true for payment created this month' do
        expect(payment.this_month?(:created_at)).to be true
      end
    end

    describe '#formatted_date' do
      it 'formats created_at date' do
        formatted = payment.formatted_date(:created_at)
        expect(formatted).to match(%r{\d{2}/\d{2}/\d{4}})
      end
    end

    describe '#formatted_datetime' do
      it 'formats created_at datetime' do
        formatted = payment.formatted_datetime(:created_at)
        expect(formatted).to match(%r{\d{2}/\d{2}/\d{4} à \d{2}:\d{2}})
      end
    end
  end
end
