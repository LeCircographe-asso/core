# frozen_string_literal: true

require 'rails_helper'

RSpec.describe People::AccountMerger do
  let(:source_person) { create(:person, email: 'source@example.com') }
  let(:target_person) { create(:person, email: 'target@example.com') }

  describe '#call' do
    context 'with valid params' do
      it 'transfers memberships, payments and subscriptions' do
        membership = create(:membership, person: source_person)
        payment = create(:payment, person: source_person)
        book = create(:contribution, person: source_person)

        result = described_class.new(
          source_person: source_person,
          target_person: target_person,
          actor_id: create(:user).id
        ).call

        expect(result.success?).to be(true)
        expect(membership.reload.person).to eq(target_person)
        expect(payment.reload.person).to eq(target_person)
        expect(book.reload.person).to eq(target_person)
      end

      it 'transfers member number histories before destroying source' do
        history = create(:member_number_history, person: source_person, member_number: "26U001")

        result = described_class.new(
          source_person: source_person,
          target_person: target_person
        ).call

        expect(result.success?).to be(true)
        expect(history.reload.person_id).to eq(target_person.id)
        expect(Person.exists?(source_person.id)).to be false
      end

      it 'destroys the source person by default' do
        result = described_class.new(
          source_person: source_person,
          target_person: target_person
        ).call

        expect(result.success?).to be(true)
        expect(Person.exists?(source_person.id)).to be_falsey
      end
    end

    context 'with real records on both sides' do
      let(:admin) { create(:user, :admin) }
      let(:circus_type) { create(:membership_type, category: :circus) }

      def merge!
        described_class.new(source_person_id: source_person.id, target_person_id: target_person.id, actor_id: admin.id).call
                       .tap { |result| raise result.message unless result.success? }
      end

      it 'moves a payment recorded at the desk, with its lines' do
        membership = create(:membership, person: source_person)
        recorded = People::PaymentRecorder.new(
          person: source_person, recorded_by: admin, total_cents: 1000,
          payment_lines: [ { item_type: 'Membership', item_id: membership.id, amount_cents: 1000, description: 'Adhésion' } ]
        ).call

        merge!

        expect(recorded.payment.reload.person).to eq(target_person)
        expect(recorded.payment.payment_lines.sole.person).to eq(target_person)
      end

      it 'moves messages, bug reports and import lines, conflicts included' do
        run = ImportRun.create!(user: admin, filename: 'x.csv', file: { io: StringIO.new('x'), filename: 'x.csv' })
        line = run.import_rows.create!(line_number: 2, status: :created, person: source_person)
        conflict = run.import_rows.create!(line_number: 3, status: :conflict, conflicting_person_ids: [ source_person.id, target_person.id ])
        report = create(:bug_report, person: source_person)

        merge!

        expect(line.reload.person).to eq(target_person)
        expect(conflict.reload.conflicting_person_ids).to eq([ target_person.id ])
        expect(report.reload.person).to eq(target_person)
      end

      it 'keeps the journal of the record that goes away' do
        entry = JournalEntry.create!(event: 'person.archived', audience: JournalEntry::EVENTS.fetch('person.archived'),
                                     person: source_person, data: {})

        merge!

        expect(entry.reload.person).to eq(target_person)
      end

      it 'handles every table that points to a person' do
        tables = ApplicationRecord.connection.tables.select do |table|
          ApplicationRecord.connection.foreign_keys(table).any? { |key| key.to_table == 'people' }
        end

        expect(tables).to match_array(%w[
          attendances bug_reports contact_messages contributions import_rows member_number_histories memberships
          newsletter_subscribers payment_lines payments
          users
          journal_entries
        ])
      end

      it 'keeps one attendance for a same training and gives the extra session back' do
        list = create(:attendance_list)
        packs = [ source_person, target_person ].map { |person| create(:contribution, person: person, sessions_remaining: 5) }
        packs.each { |pack| create(:membership, membership_type: circus_type, person: pack.person) }
        packs.each { |pack| create(:attendance, person: pack.person, attendance_list: list, contribution: pack) }

        merge!

        expect(target_person.attendances.reload.sole.contribution).to eq(packs.last)
        expect(packs.map { |pack| pack.reload.sessions_remaining }).to eq([ 5, 4 ])
      end

      it 'keeps the attendance that used a session' do
        list = create(:attendance_list)
        create(:membership, membership_type: circus_type, person: source_person)
        pack = create(:contribution, person: source_person, sessions_remaining: 5)
        create(:attendance, person: source_person, attendance_list: list, contribution: pack)
        create(:attendance, person: target_person, attendance_list: list)

        merge!

        expect(target_person.attendances.reload.sole.contribution).to eq(pack)
        expect(pack.reload.sessions_remaining).to eq(4)
      end

      it 'keeps a training and an event of the same day' do
        create(:attendance, person: source_person, attendance_list: create(:attendance_list))
        create(:attendance, person: target_person, attendance_list: create(:attendance_list, :event))

        merge!

        expect(target_person.attendances.reload.count).to eq(2)
      end

      it 'keeps one running membership: Circus before Basic' do
        circus = create(:membership, membership_type: circus_type, person: source_person, started_at: Date.current, ended_at: 6.months.from_now)
        basic = create(:membership, person: target_person, membership_type: create(:membership_type, category: :basic),
                                    started_at: Date.current, ended_at: 1.year.from_now)

        merge!

        expect(target_person.memberships.ongoing).to eq([ circus ])
        expect(basic.reload).to be_inactive
      end

      it 'never removes the only membership that covers today for one that starts later' do
        later = create(:membership, membership_type: circus_type, person: source_person, started_at: 1.month.from_now, ended_at: 1.year.from_now)
        basic = create(:membership, person: target_person, membership_type: create(:membership_type, category: :basic),
                                    started_at: 1.month.ago, ended_at: 6.months.from_now)

        merge!

        expect(target_person.memberships.ongoing).to eq([ basic ])
        expect(later.reload).to be_active
      end

      it 'keeps past memberships and a renewal that follows' do
        past = create(:membership, membership_type: circus_type, person: source_person, started_at: 2.years.ago, ended_at: 1.year.ago)
        current = create(:membership, membership_type: circus_type, person: target_person, started_at: 11.months.ago, ended_at: 10.days.from_now)
        renewal = create(:membership, membership_type: circus_type, person: source_person, started_at: 11.days.from_now, ended_at: 1.year.from_now)

        merge!

        expect([ past, current, renewal ].map { |membership| membership.reload.status }).to all(eq('active'))
      end

      it 'fills what the kept record does not know, without replacing anything' do
        source_person.update!(phone: '0612345678', birth_date: '1990-05-01', town: 'Toulouse', member_number: '26C001')
        create(:member_number_history, person: source_person, member_number: '26C001')
        target_person.update!(town: 'Albi', phone: nil, birth_date: nil, member_number: nil)

        merge!

        expect(target_person.reload).to have_attributes(
          email: 'target@example.com', phone: '0612345678', birth_date: Date.new(1990, 5, 1), town: 'Albi', member_number: '26C001'
        )
      end

      it 'keeps the number of the kept record and files the other in its history' do
        source_person.update!(member_number: '26C001')
        target_person.update!(member_number: '26C002')
        create(:member_number_history, person: source_person, member_number: '26C001')
        create(:member_number_history, person: target_person, member_number: '26C002')

        merge!

        expect(target_person.reload.member_number).to eq('26C002')
        expect(target_person.current_member_number_history.member_number).to eq('26C002')
        expect(target_person.member_number_histories.historical.order(:assigned_at).map(&:member_number)).to eq([ '26C001' ])
      end
    end

    context 'with contributions and a reduced rate on the record that goes' do
      let(:admin) { create(:user, :admin) }

      def merge!
        described_class.new(source_person_id: source_person.id, target_person_id: target_person.id, actor_id: admin.id).call
                       .tap { |result| raise result.message unless result.success? }
      end

      it 'sets the pack aside when the kept record has a running formula, as an upgrade does' do
        pack = create(:contribution, person: source_person, sessions_remaining: 6)
        annual = create(:contribution, person: target_person, contribution_formula: create(:contribution_formula, :annual))

        merge!

        expect(pack.reload).to have_attributes(person_id: target_person.id, status: 'suspended', sessions_remaining: 6)
        expect(annual.reload).to be_active
        expect(Contribution.packs_set_aside).to include(pack)
      end

      it 'leaves two packs running: nothing covers them' do
        packs = [ create(:contribution, person: source_person), create(:contribution, person: target_person) ]

        merge!

        expect(packs.map { |pack| pack.reload.status }).to eq(%w[active active])
      end

      it 'carries the reduced rate and its reason when the kept record has none' do
        source_person.update!(reduced_rate_eligible: true, reduced_rate_reason: 'Étudiant')

        merge!

        expect(target_person.reload).to have_attributes(reduced_rate_eligible: true, reduced_rate_reason: 'Étudiant')
      end
    end

    context 'with an online account' do
      it 'asks to keep the record that has the account' do
        create(:user, person: source_person)

        result = described_class.new(source_person: source_person, target_person: target_person).call

        expect(result.success?).to be(false)
        expect(result.message).to eq(I18n.t('services.errors.merge_source_has_account', name: source_person.full_name))
        expect(Person.exists?(source_person.id)).to be(true)
      end

      it 'refuses two accounts' do
        [ source_person, target_person ].each { |person| create(:user, person: person) }

        result = described_class.new(source_person: source_person.reload, target_person: target_person.reload).call

        expect(result.message).to eq(I18n.t('services.errors.merge_two_accounts', name: source_person.full_name))
      end
    end

    context 'with invalid params' do
      it 'fails when source equals target' do
        result = described_class.new(source_person: source_person, target_person: source_person).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t("services.errors.same_person"))
      end

      it 'fails when target missing' do
        result = described_class.new(source_person: source_person).call

        expect(result.success?).to be(false)
        expect(result.message).to include(I18n.t('services.validation.invalid_data'))
      end
    end
  end
end
