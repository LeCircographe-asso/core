# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::PaymentsService do
  let(:admin_user) { create(:user, :admin) }
  let(:person_one) { create(:person, first_name: 'Alice', last_name: 'Test', email: 'alice@example.com') }
  let(:person_two) { create(:person, first_name: 'Bob', last_name: 'Sample', email: 'bob@example.com') }

  let!(:payment_success) { create(:payment, :success, person: person_one, total_cents: 2_500, recorded_by: admin_user, created_at: Time.zone.parse('2025-02-10 10:00')) }
  let!(:payment_pending) { create(:payment, :pending, person: person_two, total_cents: 1_000, recorded_by: admin_user, created_at: Time.zone.parse('2025-02-12 12:00')) }
  let!(:donation_payment) { create(:payment, :success, person: person_one, total_cents: 5_000, recorded_by: admin_user) }
  let!(:donation_line) { create(:payment_line, payment: donation_payment, item_type: 'Donation', item_id: donation_payment.id, amount_cents: 5_000, description: 'Donation') }

  describe '#call' do
    it 'returns all payments with aggregated amounts over all dates' do
      result = described_class.new(period: 'all').call

      expect(result[:payments]).to match_array([ payment_success, payment_pending, donation_payment ])
      expect(result[:total_amount]).to eq(7_500) # only success payments counted
      expect(result[:total_donation]).to eq(5_000)
    end

    it 'counts each payment once whatever its number of lines' do
      payment = create(:payment, :success, person: person_two, total_cents: 600, recorded_by: admin_user)
      create(:payment_line, payment: payment, item_type: 'Donation', item_id: payment.id, amount_cents: 200, description: 'Don')
      [ 100, 300 ].each do |cents|
        create(:payment_line, payment: payment, item: create(:membership_type), amount_cents: cents, description: 'Adhésion')
      end

      result = described_class.new(person_id: person_two.id).call

      expect(result[:total_amount]).to eq(600)
      expect(result[:total_donation]).to eq(200)
    end

    it 'adds payments and donations of the same amount with donations_only' do
      2.times do
        payment = create(:payment, :success, person: person_two, total_cents: 5_000, recorded_by: admin_user)
        create(:payment_line, payment: payment, item_type: 'Donation', item_id: payment.id, amount_cents: 5_000, description: 'Don')
      end

      result = described_class.new(donations_only: 'true').call

      expect(result[:total_amount]).to eq(15_000)
      expect(result[:total_donation]).to eq(15_000)
    end

    it 'keeps the totals right with a search' do
      payment = create(:payment, :success, person: person_two, total_cents: 300, recorded_by: admin_user)
      create(:payment_line, payment: payment, item_type: 'Donation', item_id: payment.id, amount_cents: 200, description: 'Don')
      create(:payment_line, payment: payment, item: create(:membership_type), amount_cents: 100, description: 'Adhésion')

      expect(described_class.new(search: 'bob@').call).to include(total_amount: 300, total_donation: 200)
    end

    it 'keeps offered payments out of the money received' do
      offered = create(:payment, :success, person: person_two, total_cents: 900, payment_method: :offered, offer_reason: 'Solidarité', recorded_by: admin_user)
      create(:payment_line, payment: offered, item_type: 'Donation', item_id: offered.id, amount_cents: 900, description: 'Don')

      expect(described_class.new(period: 'all').call).to include(total_amount: 7_500, total_donation: 5_000, total_offered: 900)
    end

    it 'filters payments by person_id' do
      result = described_class.new(person_id: person_two.id).call

      expect(result[:payments]).to match_array([ payment_pending ])
    end

    it 'ignores unknown filters and returns unfiltered payments' do
      user_for_person = create(:user, :volunteer, person: person_two)
      result = described_class.new(user_id: user_for_person.id, period: 'all').call

      expect(result[:payments]).to match_array([ payment_success, payment_pending, donation_payment ])
    end

    it 'filters by status' do
      result = described_class.new(status: 'pending', period: 'all').call

      expect(result[:payments]).to match_array([ payment_pending ])
    end

    it 'filters by payment_method' do
      card_payment = create(:payment, :success, :card, person: person_two, total_cents: 3_000, recorded_by: admin_user)

      result = described_class.new(payment_method: 'card').call

      expect(result[:payments]).to match_array([ card_payment ])
    end

    it 'restricts to payments with a donation line when donations_only is set' do
      result = described_class.new(donations_only: 'true').call

      expect(result[:payments]).to match_array([ donation_payment ])
      expect(result[:total_donation]).to eq(5_000)
    end

    it 'combines donations_only with the date range' do
      result = described_class.new(donations_only: 'true', start_date: '2025-02-09', end_date: '2025-02-11').call

      expect(result[:payments]).to be_empty
    end

    it 'filters by date range' do
      params = {
        start_date: '2025-02-09',
        end_date: '2025-02-11'
      }

      result = described_class.new(params).call

      expect(result[:payments]).to match_array([ payment_success ])
    end

    it 'filters by search term across person info and amount' do
      result = described_class.new(search: 'alice').call

      expect(result[:payments]).to match_array([ payment_success, donation_payment ])

      result_amount = described_class.new(search: '1000').call
      expect(result_amount[:payments]).to match_array([ payment_pending ])
    end

    it 'finds a payment by its amount as shown on the page' do
      payment = create(:payment, person: create(:person), total_cents: 1550)

      [ '15,50', '15.50', '15,50 €', '15,5' ].each do |typed|
        expect(described_class.new(search: typed).call[:payments]).to eq([ payment ])
      end
    end

    it 'sorts by a whitelisted column and direction' do
      result = described_class.new(sort: 'created_at', direction: 'asc', period: 'all').call

      expect(result[:payments].first(2)).to eq([ payment_success, payment_pending ])
    end

    it 'falls back to created_at desc for any other sort input (no SQL in ORDER BY)' do
      result = described_class.new(sort: 'id; DROP TABLE payments', direction: 'asc, (SELECT 1)', period: 'all').call

      expect(result[:payments].to_a).to eq([ donation_payment, payment_pending, payment_success ])
    end

    it 'ignores malformed dates instead of raising and falls back to the current month' do
      result = described_class.new(start_date: '2025-13-45', end_date: 'nope').call

      expect(result[:payments]).to match_array([ donation_payment ])
      expect(result[:period].kind).to eq('month')
    end

    it 'shows the current month by default, with totals for that month only' do
      result = described_class.new.call

      expect(result[:payments]).to match_array([ donation_payment ])
      expect(result).to include(total_amount: 5_000, total_donation: 5_000)
    end

    it 'filters by week, month, quarter or year around a reference date' do
      expect(described_class.new(period: 'week', start_date: '2025-02-11').call[:payments]).to match_array([ payment_success, payment_pending ])
      expect(described_class.new(period: 'week', start_date: '2025-02-17').call[:payments]).to be_empty
      expect(described_class.new(period: 'month', start_date: '2025-02-01').call[:payments]).to match_array([ payment_success, payment_pending ])
      expect(described_class.new(period: 'quarter', start_date: '2025-03-31').call).to include(total_amount: 2_500)
      expect(described_class.new(period: 'year', start_date: '2025-06-01').call[:payments]).to match_array([ payment_success, payment_pending ])
    end

    it 'filters between free dates, either end being optional' do
      expect(described_class.new(start_date: '2025-02-11', end_date: '2025-02-12').call[:payments]).to match_array([ payment_pending ])
      expect(described_class.new(period: 'custom', end_date: '2025-02-10').call[:payments]).to match_array([ payment_success ])
    end

    it 'shows all dates by default for a person or a search' do
      expect(described_class.new(person_id: person_one.id).call[:payments]).to match_array([ payment_success, donation_payment ])
      expect(described_class.new(search: 'Alice').call[:period].kind).to eq('all')
    end
  end
end
