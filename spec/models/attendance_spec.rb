# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Attendance, type: :model do
  let(:person) { create(:person) }
  let(:circus_membership_type) { create(:membership_type, category: :circus) }
  let(:pack10_plan) { create(:contribution_formula, :pack10, membership_type: circus_membership_type) }

  describe 'associations' do
    it { should belong_to(:person) }
    it { should belong_to(:attendance_list).optional }
    it { should belong_to(:contribution).optional }
  end

  describe 'validations' do
    it 'validates presence of date' do
      attendance = build(:attendance, date: nil)
      expect(attendance).not_to be_valid
      expect(attendance.errors[:date]).to include(I18n.t('errors.messages.blank'))
    end

    context 'uniqueness' do
      it 'validates uniqueness of person per date' do
        create(:attendance, person: person, date: Date.current)
        duplicate = build(:attendance, person: person, date: Date.current)

        expect(duplicate).not_to be_valid
        expect(duplicate.errors[:person_id]).to include(I18n.t('activerecord.errors.models.attendance.attributes.person_id.daily_presence_taken'))
      end

      it 'allows a meeting, an event and a training on the same day, each once' do
        lists = %i[training meeting event].map { |type| create(:attendance_list, list_type: type) }
        lists.each { |list| create(:attendance, person: person, attendance_list: list, date: Date.current) }

        lists.each do |list|
          expect(build(:attendance, person: person, attendance_list: list, date: Date.current)).not_to be_valid
        end
        other_training = create(:attendance_list, list_type: :training)
        expect(build(:attendance, person: person, attendance_list: other_training, date: Date.current)).not_to be_valid
        expect(build(:attendance, person: person, attendance_list: create(:attendance_list, list_type: :meeting), date: Date.current)).to be_valid
      end

      it 'is also guaranteed by the database' do
        meeting = create(:attendance_list, list_type: :meeting)
        [ nil, meeting ].each do |list|
          create(:attendance, person: person, attendance_list: list, date: Date.current)
          copy = build(:attendance, person: person, attendance_list: list, date: Date.current)
          copy.valid?
          expect { described_class.transaction(requires_new: true) { copy.save!(validate: false) } }.to raise_error(ActiveRecord::RecordNotUnique)
        end
      end

      it 'freezes the type of a list once someone is on it' do
        list = create(:attendance_list, list_type: :meeting)
        create(:attendance, person: person, attendance_list: list, date: Date.current)

        expect(list.update(list_type: :training)).to be(false)
        expect(list.reload.update(name: 'Autre nom')).to be(true)
      end

      it 'allows same person on different dates' do
        create(:attendance, person: person, date: Date.current)
        different_date = build(:attendance, person: person, date: Date.yesterday)

        expect(different_date).to be_valid
      end
    end
  end

  describe 'scopes' do
    include ActiveSupport::Testing::TimeHelpers

    # Date figée : évite les flakies quand « un autre jour de la semaine » tombe le même jour que Date.current (CI / fuseaux).
    around do |example|
      travel_to(Time.zone.local(2026, 4, 29, 12, 0, 0)) { example.run }
    end

    let(:person1) { create(:person) }
    let(:person2) { create(:person) }
    let(:person3) { create(:person) }
    let!(:today_attendance) { create(:attendance, person: person1, date: Date.current) }
    let!(:this_week_attendance) { create(:attendance, person: person2, date: Date.current.beginning_of_week) }
    let!(:last_week_attendance) { create(:attendance, person: person3, date: Date.current.beginning_of_week - 1.day) }

    describe '.today' do
      it "returns only today's attendances" do
        expect(Attendance.today).to include(today_attendance)
        expect(Attendance.today).not_to include(this_week_attendance, last_week_attendance)
      end
    end

    describe '.this_week' do
      it 'returns attendances from this week' do
        this_week = Attendance.this_week
        expect(this_week).to include(today_attendance, this_week_attendance)
        expect(this_week).not_to include(last_week_attendance)
      end
    end

    describe '.this_month' do
      it 'returns attendances from this month', :disabled do
        # Temporarily disabled due to timezone/date boundary issues
        this_month = Attendance.this_month
        expect(this_month).to include(today_attendance, this_week_attendance, last_week_attendance)
      end
    end

    describe '.by_person' do
      it 'returns attendances for specific person' do
        other_person = create(:person)
        create(:attendance, person: other_person)

        attendances = Attendance.by_person(person)
        expect(attendances).to all(have_attributes(person: person))
      end
    end
  end

  describe 'callbacks' do
    describe '#set_date_if_missing' do
      it 'does not override existing date when set' do
        custom_date = 5.days.ago.to_date
        attendance = build(:attendance, date: custom_date)
        attendance.save!

        expect(attendance.date).to eq(custom_date)
      end
    end

    describe '#decrement_contribution' do
      context 'with attendance_list and contribution' do
        let!(:contribution) do
          person.current_membership || create(:membership, person: person, membership_type: circus_membership_type)
          create(:contribution, person: person, contribution_formula: pack10_plan, sessions_remaining: 5)
        end
        let(:attendance_list) { create(:attendance_list) }

        it 'decrements contribution sessions when attendance created' do
          create(:attendance, person: person, attendance_list: attendance_list, contribution: contribution)

          contribution.reload
          expect(contribution.sessions_remaining).to eq(4)
        end

        it 'calls use_session! method' do
          allow(contribution).to receive(:use_session!).and_return(true)

          create(:attendance, person: person, attendance_list: attendance_list, contribution: contribution)

          expect(contribution).to have_received(:use_session!)
        end

        it 'does not decrement if attendance_list is nil' do
          contribution = create(:contribution, person: person, contribution_formula: pack10_plan, sessions_remaining: 5)

          create(:attendance, person: person, contribution: contribution)

          contribution.reload
          expect(contribution.sessions_remaining).to eq(5)
        end
      end

      context 'without contribution' do
        it 'creates attendance successfully' do
          attendance_list = create(:attendance_list)
          attendance = build(:attendance, person: person, attendance_list: attendance_list, contribution: nil)

          expect { attendance.save! }.not_to raise_error
        end
      end
    end
  end

  describe 'edge cases' do
    it 'handles attendance without attendance_list' do
      attendance = build(:attendance, attendance_list: nil)
      expect(attendance).to be_valid
    end
  end

  describe 'live register' do
    let(:list) { create(:attendance_list) }

    def refresh_of(list)
      have_enqueued_job(Turbo::Streams::BroadcastStreamJob)
        .with(list.to_gid_param, content: a_string_including('action="refresh"'))
    end

    it 'refreshes the open register page on a check-in' do
      expect { create(:attendance, attendance_list: list) }.to refresh_of(list)
    end

    it 'refreshes the open register page when a presence is removed' do
      attendance = create(:attendance, attendance_list: list)

      expect { attendance.destroy }.to refresh_of(list)
    end

    it 'broadcasts nothing for a presence outside any register' do
      expect { create(:attendance, attendance_list: nil) }.not_to have_enqueued_job(Turbo::Streams::BroadcastStreamJob)
    end
  end
end
