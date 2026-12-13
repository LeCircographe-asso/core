# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AttendanceManagement::CheckInService do
  include ActiveSupport::Testing::TimeHelpers

  let(:attendance_list) { create(:attendance_list, status: :open, list_type: :training) }
  let(:person) { create(:person, :with_circus_membership) }
  let(:pack_plan) { create(:contribution_formula, :pack10) }
  let!(:contribution) { create(:contribution, person: person, contribution_formula: pack_plan, sessions_remaining: 5) }

  describe '#call' do
    it 'creates attendance using existing list and contribution' do
      result = described_class.new(person_id: person.id, attendance_list_id: attendance_list.id, contribution_id: contribution.id).call

      expect(result.success?).to be true
      expect(result.attendance.attendance_list).to eq(attendance_list)
      expect(result.attendance.contribution).to eq(contribution)
    end

    it 'auto-selects usable contribution when none provided' do
      result = described_class.new(person_id: person.id, attendance_list_id: attendance_list.id).call

      expect(result.success?).to be true
      expect(result.attendance.contribution).to eq(contribution)
    end

    it 'creates list automatically when missing' do
      result = described_class.new(person_id: person.id).call

      expect(result.success?).to be true
      expect(result.attendance.attendance_list.list_type).to eq('training')
    end

    it 'creates list automatically when missing even on a Monday (off-schedule opening, e.g. holiday week)' do
      travel_to Date.current.next_occurring(:monday).beginning_of_day + 12.hours do
        result = described_class.new(person_id: person.id).call

        expect(result.success?).to be true
        expect(result.attendance.attendance_list.list_type).to eq('training')
      end
    end

    it 'returns failure when person not found' do
      result = described_class.new(person_id: 999_999).call

      expect(result.success?).to be false
      expect(result.message).to include(I18n.t("services.errors.record_not_found"))
    end
  end

  describe 'a visitor with a Basic membership' do
    let(:visitor) { create(:person, :with_basic_membership) }

    def check_in(**options)
      described_class.new(person_id: visitor.id, attendance_list_id: attendance_list.id, **options).call
    end

    it 'is recorded without a contribution' do
      expect(check_in.attendance).to have_attributes(person: visitor, contribution: nil)
    end

    it 'is recorded without touching an old pack, used up or not' do
      used_up = create(:contribution, person: visitor, contribution_formula: pack_plan, sessions_remaining: 0, status: :consumed)
      left = create(:contribution, person: visitor, contribution_formula: pack_plan, sessions_remaining: 5)

      expect(check_in.attendance).to have_attributes(contribution: nil)
      expect(used_up.reload.sessions_remaining).to eq(0)
      expect(left.reload.sessions_remaining).to eq(5)
    end
  end

  describe 'a contribution that cannot be used' do
    let(:member) { create(:person, :with_circus_membership) }
    let!(:pack) { create(:contribution, person: member, contribution_formula: pack_plan, sessions_remaining: 4) }

    def check_in(**options)
      described_class.new(person_id: member.id, attendance_list_id: attendance_list.id, **options).call
    end

    [ { status: :consumed, sessions_remaining: 0 }, { status: :suspended }, { status: :inactive } ].each do |state|
      it "blocks the check-in when it is #{state[:status]}" do
        pack.update!(state)

        expect { expect(check_in.success?).to be(false) }.not_to change(Attendance, :count)
        expect { expect(check_in(contribution_id: pack.id).success?).to be(false) }.not_to change(Attendance, :count)
      end
    end

    it 'blocks a Circus member who never had a contribution' do
      pack.destroy!

      expect { expect(check_in.success?).to be(false) }.not_to change(Attendance, :count)
    end

    it 'never uses the last session twice, even read at the same moment' do
      pack.update!(sessions_remaining: 1)
      copies = Array.new(2) { Contribution.find(pack.id) }
      others = Array.new(2) { create(:person, :with_circus_membership) }
      attend = ->(i) { Attendance.create!(person: others[i], contribution: copies[i], attendance_list: attendance_list, date: Date.current) }

      attend.call(0)
      expect { attend.call(1) }.to raise_error(ActiveRecord::RecordInvalid)
      expect(Attendance.where(contribution: pack).count).to eq(1)
      expect(pack.reload.sessions_remaining).to eq(0)
    end

    it 'uses a session when the lender has no Circus membership any more' do
      friend = create(:person, :with_circus_membership)
      member.memberships.find_each { |membership| membership.update!(status: :inactive) }

      result = described_class.new(person_id: friend.id, attendance_list_id: attendance_list.id, contribution_id: pack.id).call

      expect(result.success?).to be(true)
      expect(pack.reload.sessions_remaining).to eq(3)
    end

    it 'does not reactivate a stopped contribution when an attendance is removed' do
      attendance = check_in(contribution_id: pack.id).attendance
      pack.reload.update!(status: :suspended)

      AttendanceManagement::AttendanceRemover.new(attendance_id: attendance.id).call

      expect(pack.reload).to have_attributes(status: 'suspended', sessions_remaining: 4)
    end
  end

  describe 'lending a contribution to someone else' do
    let(:owner) { create(:person, :with_circus_membership) }
    let(:borrowed_pack10) { create(:contribution, person: owner, contribution_formula: pack_plan, sessions_remaining: 4) }

    context 'when the recipient has an active circus membership' do
      let(:recipient) { create(:person, :with_circus_membership) }

      it 'creates the attendance and decrements the lender contribution' do
        result = described_class.new(person_id: recipient.id, attendance_list_id: attendance_list.id, contribution_id: borrowed_pack10.id).call

        expect(result.success?).to be true
        expect(result.attendance.person).to eq(recipient)
        expect(result.attendance.contribution).to eq(borrowed_pack10)
        expect(borrowed_pack10.reload.sessions_remaining).to eq(3)
      end
    end

    context 'when the recipient has no active circus membership' do
      let(:recipient) { create(:person, :with_basic_membership) }

      it 'fails without creating an attendance or decrementing the contribution' do
        expect do
          result = described_class.new(person_id: recipient.id, attendance_list_id: attendance_list.id, contribution_id: borrowed_pack10.id).call
          expect(result.success?).to be false
        end.not_to(change { borrowed_pack10.reload.sessions_remaining })
      end
    end
  end
end
