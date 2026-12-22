# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AttendanceLists::Deleter do
  let(:admin_user) { create(:user, :admin) }
  let!(:attendance_list) { create(:attendance_list) }

  describe '#call' do
    context 'with valid attributes' do
      it 'destroys the attendance list and returns success' do
        params = { attendance_list_id: attendance_list.id, deleted_by_id: admin_user.id }

        expect do
          result = described_class.new(params).call
          expect(result.success?).to be true
        end.to change(AttendanceList, :count).by(-1)
      end

      it 'fires attendance_list.deleted instrumentation' do
        params = { attendance_list_id: attendance_list.id, deleted_by_id: admin_user.id }

        expect do
          described_class.new(params).call
        end.to instrument('attendance_list.deleted')
      end
    end

    context 'when attendances used Pack 10 sessions' do
      let(:person) { create(:person, :with_circus_membership) }
      let(:pack) { create(:contribution, person: person, contribution_formula: create(:contribution_formula, :pack10), sessions_remaining: 6) }
      let(:params) { { attendance_list_id: attendance_list.id, deleted_by_id: admin_user.id } }

      before do
        create(:attendance, person: person, attendance_list: attendance_list, contribution: pack, date: Date.current)
        create(:attendance, person: create(:person, :with_circus_membership), attendance_list: attendance_list, contribution: pack, date: Date.current)
      end

      it 'gives every session back' do
        before_delete = pack.reload.sessions_remaining

        expect(described_class.new(params).call.success?).to be true
        expect(pack.reload.sessions_remaining).to eq(before_delete + 2)
      end

      it 'writes the counts to the journal' do
        expect { described_class.new(params).call }.to change(JournalEntry, :count).by(1)
        expect(JournalEntry.last.data).to include('attendances' => 2, 'sessions_refunded' => 2)
      end
    end

    context 'with invalid attributes' do
      it 'fails when attendance_list_id is missing' do
        result = described_class.new(deleted_by_id: admin_user.id).call

        expect(result.success?).to be false
        expect(result.message).to include(I18n.t('services.validation.invalid_data'))
      end

      it 'fails when attendance list does not exist' do
        result = described_class.new(attendance_list_id: 999_999, deleted_by_id: admin_user.id).call

        expect(result.success?).to be false
        expect(result.message).to include(I18n.t("services.errors.record_not_found"))
      end

      it 'fails when user does not exist' do
        result = described_class.new(attendance_list_id: attendance_list.id, deleted_by_id: 999_999).call

        expect(result.success?).to be false
        expect(result.message).to include(I18n.t("services.errors.record_not_found"))
      end
    end
  end
end
