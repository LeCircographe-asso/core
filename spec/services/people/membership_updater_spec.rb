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

    it "writes the correction to the journal, with who made it" do
      expect do
        described_class.new(membership: membership, membership_type_id: new_type.id, updated_by_id: admin_user.id).call
      end.to change(JournalEntry.where(event: "membership.corrected", person: person, actor: admin_user), :count).by(1)

      expect(JournalEntry.last.data["changes"]).to include("membership_type_id" => [ old_type.id, new_type.id ])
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

    it "keeps the payment" do
      payment = create(:payment, person: person)
      line = create(:payment_line, payment: payment, item: membership, amount_cents: 1500)

      expect(correct(membership_type_id: new_type.id)).to be_success
      expect(line.reload.amount_cents).to eq(1500)
    end

    describe "member number (YYTNNN, C = Circus, U = Basic)" do
      let(:year) { membership.started_at.year.to_s.last(2) } # can be last year: the number follows the start date

      before { person.update!(member_number: "#{year}U901") }

      it "gives a Circus number when a Basic membership is corrected to Circus, and keeps the old one in the history" do
        result = correct(membership_type_id: new_type.id)

        expect(result).to be_success
        expect(result.new_member_number).to match(/\A#{year}C\d{3}\z/)
        expect(person.reload.member_number).to eq(result.new_member_number)
        expect(person.member_number_histories.find_by(member_number: "#{year}U901").replaced_at).to be_present
        expect(person.member_number_histories.find_by(member_number: result.new_member_number).notes)
          .to include("Correction du type d'adhésion", admin_user.email)
      end

      it "gives the number of the year the membership started, where the history and the export look for it" do
        started = Date.new(Date.current.year - 1, 12, 31)
        membership.update!(started_at: started, ended_at: started + 1.year)
        last_year = started.year.to_s.last(2)

        result = correct(membership_type_id: new_type.id)

        expect(result.new_member_number).to match(/\A#{last_year}C\d{3}\z/)
        expect(person.member_number_histories.find_by(member_number: result.new_member_number).year).to eq(started.year)
      end

      it "keeps the number when the letter does not change" do
        other_basic = create(:membership_type, :basic)

        result = correct(membership_type_id: other_basic.id)

        expect(result.new_member_number).to be_nil
        expect(person.reload.member_number).to eq("#{year}U901")
      end

      it "keeps the number when only the dates change" do
        expect(correct(ended_at: membership.ended_at - 1.day).new_member_number).to be_nil
        expect(person.reload.member_number).to eq("#{year}U901")
      end

      it "keeps a number that already matches the corrected type (Circus number on a Basic membership)" do
        person.update!(member_number: "#{year}C902")

        expect(correct(membership_type_id: new_type.id).new_member_number).to be_nil
        expect(person.reload.member_number).to eq("#{year}C902")
      end

      it "changes nothing when the correction is refused" do
        volunteer = create(:user, :volunteer)

        described_class.new(membership: membership, membership_type_id: new_type.id, updated_by_id: volunteer.id).call

        expect(person.reload.member_number).to eq("#{year}U901")
        expect(person.member_number_histories).to be_empty
      end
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
