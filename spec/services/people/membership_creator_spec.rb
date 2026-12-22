# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::MembershipCreator do
  describe "#call" do
    let(:person) { create(:person, :without_membership) }
    let(:membership_type) { create(:membership_type, :basic) }
    let(:admin_user) { create(:user, :admin) }

    it "creates a membership and payment" do
      result = described_class.new(
        person: person,
        membership_type_id: membership_type.id,
        payment_method: "cash",
        recorded_by_id: admin_user.id
      ).call

      expect(result.success?).to be(true)
      expect(result.membership).to be_present
      expect(result.payment).to be_present
    end

    it "returns already_existed when person already has an active membership" do
      create(:membership, :active, :current, person: person, membership_type: membership_type)

      result = described_class.new(
        person: person,
        membership_type_id: membership_type.id,
        payment_method: "cash",
        recorded_by_id: admin_user.id
      ).call

      expect(result.success?).to be(true)
      expect(result.already_existed).to be(true)
      expect(result.payment).to be_nil
    end

    it "creates a renewal starting after the current membership when started_at follows its end" do
      current = create(:membership, :active, :expiring, person: person, membership_type: membership_type)

      result = described_class.new(
        person: person,
        membership_type_id: membership_type.id,
        payment_method: "cash",
        recorded_by_id: admin_user.id,
        started_at: current.ended_at + 1.day
      ).call

      expect(result.success?).to be(true)
      expect(result.already_existed).to be(false)
      expect(result.membership.started_at).to eq(current.ended_at + 1.day)
      expect(current.reload).to be_active
    end

    context "when the person already has a member number (reprise after expiration)" do
      let(:person) { create(:person, :with_member_number, :with_expired_membership) }

      it "reissues a new member number and tracks the change in history" do
        old_number = person.member_number

        result = described_class.new(
          person: person,
          membership_type_id: membership_type.id,
          payment_method: "cash",
          recorded_by_id: admin_user.id
        ).call

        expect(result.success?).to be(true)
        expect(result.already_existed).to be(false)
        expect(result.member_number_changed).to be(true)
        expect(result.old_member_number).to eq(old_number)
        expect(result.new_member_number).not_to eq(old_number)

        person.reload
        expect(person.member_number).to eq(result.new_member_number)
        expect(MemberNumbers::Policy.valid_format?(person.member_number)).to be(true)

        histories = person.member_number_histories.order(:id)
        expect(histories.map(&:member_number)).to eq([ old_number, result.new_member_number ])
        expect(histories.first.replaced_at).to be_present
        expect(histories.last.replaced_at).to be_nil
        expect(histories.last.membership_type).to eq("Basique")
      end

      it "backfills a closed history entry for a member number that predates history tracking" do
        # :with_member_number pose le numéro directement (comme le fait l'import CSV),
        # sans jamais créer d'entrée member_number_histories.
        expect(person.member_number_histories).to be_empty
        old_number = person.member_number

        described_class.new(
          person: person,
          membership_type_id: membership_type.id,
          payment_method: "cash",
          recorded_by_id: admin_user.id
        ).call

        old_entry = person.member_number_histories.find_by(member_number: old_number)
        expect(old_entry).to be_present
        expect(old_entry.replaced_at).to be_present
        expect(old_entry.assigned_at).to be_within(1.second).of(person.created_at)
      end
    end

    context "when a renewal sold in December starts in January" do
      include ActiveSupport::Testing::TimeHelpers

      let(:circus) { create(:membership_type, :circus) }
      let(:person) { create(:person, :without_membership, member_number: "26C001") }

      before { travel_to Time.zone.local(2026, 12, 19, 19) }
      after { travel_back }

      it "gives a number of the year the membership starts, which the member sheet finds" do
        create(:membership, person: person, membership_type: circus, started_at: Date.new(2026, 1, 5), ended_at: Date.new(2027, 1, 5), status: :active)

        result = described_class.new(person: person, membership_type_id: circus.id, recorded_by_id: admin_user.id, started_at: Date.new(2027, 1, 6)).call

        expect(result.new_member_number).to start_with("27C")
        expect(person.member_number_histories.order(:id).pluck(:member_number, :year)).to eq([ [ "26C001", 2026 ], [ result.new_member_number, 2027 ] ])
        rows = CSV.parse(Exports::MemberSheet.new.to_csv.delete_prefix(Exports::Base::BOM), headers: true)
        expect(rows.pluck("N° adhérent")).to contain_exactly("26C001", result.new_member_number)
      end
    end

    context "when the membership is the person's first (no member number yet)" do
      it "does not report a member number change" do
        result = described_class.new(
          person: person,
          membership_type_id: membership_type.id,
          payment_method: "cash",
          recorded_by_id: admin_user.id
        ).call

        expect(result.member_number_changed).to be(false)
        expect(result.old_member_number).to be_nil
        expect(result.new_member_number).to be_nil
      end
    end
  end
end
