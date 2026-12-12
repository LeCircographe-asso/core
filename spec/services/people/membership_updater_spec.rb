# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::MembershipUpdater do
  describe "#call" do
    let(:person) { create(:person, :without_membership) }
    let(:old_type) { create(:membership_type, :basic) }
    let(:new_type) { create(:membership_type, :circus) }
    let(:membership) { create(:membership, :active, :current, person: person, membership_type: old_type) }
    let(:admin_user) { create(:user, :admin) }

    it "updates membership type and dates" do
      result = described_class.new(
        membership: membership,
        membership_type_id: new_type.id,
        started_at: Date.current - 2.days,
        ended_at: Date.current + 10.months,
        updated_by_id: admin_user.id
      ).call

      expect(result.success?).to be(true)
      expect(membership.reload.membership_type).to eq(new_type)
      expect(membership.started_at).to eq(Date.current - 2.days)
    end

    it "fails when non-admin tries to update membership" do
      volunteer = create(:user, :volunteer)
      result = described_class.new(
        membership: membership,
        membership_type_id: new_type.id,
        updated_by_id: volunteer.id
      ).call

      expect(result.success?).to be(false)
      expect(result.message).to include(I18n.t("services.errors.insufficient_permissions.membership_update"))
      expect(membership.reload.membership_type).to eq(old_type)
    end

    def correct(**)
      described_class.new(membership: membership, membership_type_id: old_type.id, updated_by_id: admin_user.id, **).call
    end

    it "keeps the payment and the member number" do
      person.update!(member_number: "26U901")
      payment = create(:payment, person: person)
      line = create(:payment_line, payment: payment, item: membership, amount_cents: 1500)

      expect(correct(membership_type_id: new_type.id)).to be_success
      expect(line.reload.amount_cents).to eq(1500)
      expect(person.reload.member_number).to eq("26U901")
    end

    it "refuses dates that do not cover today, and says how to stop the membership" do
      [ { started_at: Date.tomorrow }, { ended_at: Date.yesterday } ].each do |dates|
        expect { @result = correct(**dates) }.not_to(change { membership.reload.attributes })
        expect(@result.message).to eq(I18n.t("services.errors.membership_correction.dates"))
      end
    end

    it "refuses dates that overlap a renewal already sold" do
      renewal = create(:membership, :active, person: person, membership_type: old_type,
                                    started_at: membership.ended_at + 1.day, ended_at: membership.ended_at + 1.year)

      result = correct(ended_at: renewal.started_at + 1.month)

      expect(result).not_to be_success
      expect(result.message).to include(I18n.l(renewal.started_at.to_date))
    end

    it "refuses a type this person cannot have" do
      reduced = create(:membership_type, :circus_reduced)
      archived = create(:membership_type, :circus, effective_until: Date.yesterday)

      expect([ reduced, archived ].map { |type| correct(membership_type_id: type.id).success? }).to eq([ false, false ])
    end

    it "asks for what the new type requires" do
      person.update!(birth_date: 10.years.ago.to_date, emergency_contact_name: nil, emergency_contact_phone: nil)

      expect(correct(membership_type_id: new_type.id)).not_to be_success
    end

    it "keeps a Circus membership that a running contribution needs" do
      membership.update!(membership_type: new_type)
      create(:contribution, person: person)

      result = correct(membership_type_id: old_type.id)

      expect(result.message).to eq(I18n.t("services.errors.membership_correction.active_contributions"))
      expect(membership.reload.membership_type).to eq(new_type)
    end
  end
end
