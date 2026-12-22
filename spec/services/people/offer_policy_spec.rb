# frozen_string_literal: true

require 'rails_helper'

RSpec.describe People::OfferPolicy do
  let(:person) { create(:person) }

  describe '.validate!' do
    it 'lets a volunteer offer a membership or an upgrade, with a reason' do
      volunteer = create(:user, :volunteer)

      %w[membership membership_upgrade].each do |offer_type|
        offer = { recorded_by: volunteer, person: person, offer_type: offer_type }
        expect(described_class.validate!(**offer, offer_reason: 'Marché de Noël')).to be(true)
        expect { described_class.validate!(**offer, offer_reason: ' ') }.to raise_error(/raison/)
      end
    end

    it 'raises for a volunteer offering a contribution' do
      volunteer = create(:user, :volunteer)

      expect do
        described_class.validate!(
          recorded_by: volunteer,
          person: person,
          offer_type: 'contribution',
          offer_reason: 'Bénévolat'
        )
      end.to raise_error(/admins et super-admins/)
    end

    it 'raises when no reason is given, even for an admin' do
      admin = create(:user, :admin)

      expect do
        described_class.validate!(
          recorded_by: admin,
          person: person,
          offer_type: 'membership',
          offer_reason: ''
        )
      end.to raise_error(/raison/)
    end

    it 'succeeds for an admin with a reason' do
      admin = create(:user, :admin)

      expect(
        described_class.validate!(
          recorded_by: admin,
          person: person,
          offer_type: 'membership',
          offer_reason: 'Geste commercial'
        )
      ).to be(true)
    end
  end
end
