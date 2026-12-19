# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Person, type: :model do
  describe 'validations' do
    it 'can be created' do
      person = Person.new(first_name: 'John', last_name: 'Doe')
      expect(person).to be_present
    end

    it 'requires first_name' do
      person = Person.new(last_name: 'Doe')
      expect(person).not_to be_valid
      expect(person.errors[:first_name]).to include(I18n.t('errors.messages.blank'))
    end

    it 'requires last_name' do
      person = Person.new(first_name: 'John')
      expect(person).not_to be_valid
      expect(person.errors[:last_name]).to include(I18n.t('errors.messages.blank'))
    end

    it 'allows blank email even if newsletter_subscribed is true' do
      person = build(:person, email: nil, newsletter_subscribed: true)

      expect(person).to be_valid
    end

    it 'allows blank email when newsletter_subscribed is false' do
      person = build(:person, email: nil, newsletter_subscribed: false)

      expect(person).to be_valid
    end

    it 'rejects a phone number containing letters' do
      person = Person.new(first_name: 'John', last_name: 'Doe', phone: 'not-a-phone')
      expect(person).not_to be_valid
      expect(person.errors[:phone]).to be_present
    end

    it 'accepts common phone formats (spaces, international prefix)' do
      person = build(:person, phone: '+33 6 12 34 56 78')
      expect(person).to be_valid
    end

    it 'rejects an emergency contact phone containing letters' do
      person = Person.new(first_name: 'John', last_name: 'Doe', emergency_contact_phone: 'call-me')
      expect(person).not_to be_valid
      expect(person.errors[:emergency_contact_phone]).to be_present
    end

    it 'rejects an email without a valid format' do
      person = Person.new(first_name: 'John', last_name: 'Doe', email: 'not-an-email')
      expect(person).not_to be_valid
      expect(person.errors[:email]).to be_present
    end

    it 'validates email uniqueness' do
      create(:person, email: 'test@example.com')
      person = Person.new(first_name: 'John', last_name: 'Doe', email: 'test@example.com')
      expect(person).not_to be_valid
      expect(person.errors[:email]).to include(I18n.t('errors.messages.taken'))
    end

    it "refuses an address no message can reach, but leaves an older record editable" do
      expect(build(:person, email: "lea@gmail")).not_to be_valid

      person = create(:person)
      person.update_columns(email: "lea@gmail") # rubocop:disable Rails/SkipsModelValidations
      expect(person.reload.update(phone: "0611223344")).to be(true)
    end

    it "refuses a birth date in the future or over 120 years ago, named in French" do
      [ 1.day.from_now, 121.years.ago ].each do |date|
        person = build(:person, birth_date: date.to_date)
        expect(person).not_to be_valid
        expect(person.errors.full_messages.to_sentence).to start_with("Date de naissance")
      end
    end

    it "refuses a name longer than 100 characters" do
      expect(build(:person, last_name: "A" * 101)).not_to be_valid
    end

    it "blocks an email already used by another user's account" do
      other_person = create(:person, email: "other.person@example.com")
      create(:user, person: other_person, email_address: "claimed@example.com")

      person = build(:person, email: "claimed@example.com")

      expect(person).not_to be_valid
      expect(person.errors[:email]).to include("est déjà utilisée par un autre compte web")
    end

    it "allows a person email when it matches their own user account email" do
      person = create(:person, email: "same.identity@example.com")
      create(:user, person: person, email_address: "same.identity@example.com")

      expect(person).to be_valid
    end

    it 'validates phone uniqueness' do
      create(:person, phone: '0123456789')
      person = Person.new(first_name: 'John', last_name: 'Doe', phone: '0123456789')
      expect(person).not_to be_valid
      expect(person.errors[:phone]).to include(I18n.t('errors.messages.taken'))
    end

    it 'validates member_number uniqueness' do
      create(:person, member_number: '25U001')
      person = Person.new(first_name: 'John', last_name: 'Doe', member_number: '25U001')
      expect(person).not_to be_valid
      expect(person.errors[:member_number]).to include(I18n.t('errors.messages.taken'))
    end

    # DEPRECATED: Person can exist without membership (newsletter subscribers, prospects, etc.)
    # The validation must_have_active_membership is not currently activated in the model
    # it "must have active membership unless skip_membership_validation is true" do
    #   person = create(:person, :without_membership)
    #   person.skip_membership_validation = false
    #
    #   expect(person).not_to be_valid
    #   expect(person.errors[:base]).to include("Une adhésion active est obligatoire")
    # end

    it 'allows no active membership if skip_membership_validation is true' do
      person = create(:person)
      person.skip_membership_validation = true
      person.memberships.destroy_all

      expect(person).to be_valid
    end

    it 'requires a reduced rate reason when reduced rate is enabled' do
      person = build(:person, reduced_rate_eligible: true, reduced_rate_reason: nil)

      expect(person).not_to be_valid
      expect(person.errors[:reduced_rate_reason]).to include("doit être renseigné pour un tarif réduit")
    end

    it 'requires a text proof when reduced rate reason is Autre' do
      person = build(:person, reduced_rate_eligible: true, reduced_rate_reason: "Autre", reduced_rate_proof: nil)

      expect(person).not_to be_valid
      expect(person.errors[:reduced_rate_proof]).to include("doit être renseigné quand la raison de tarif réduit est Autre")
    end

    it 'accepts Autre when a text proof is provided' do
      person = build(:person, reduced_rate_eligible: true, reduced_rate_reason: "Autre", reduced_rate_proof: "Situation sociale exceptionnelle")

      expect(person).to be_valid
    end
  end

  describe 'associations' do
    it 'can have a user account' do
      person = create(:person)
      user = create(:user, person: person)
      expect(person.user).to eq(user)
    end

    it 'can have multiple memberships' do
      person = create(:person)
      membership1 = create(:membership, person: person, started_at: 1.year.ago, ended_at: 6.months.ago, status: :inactive)
      membership2 = create(:membership, person: person, started_at: 3.months.ago, ended_at: 9.months.from_now, status: :active)

      expect(person.memberships).to include(membership1, membership2)
    end

    it 'can have multiple payments' do
      person = create(:person)
      payment1 = create(:payment, person: person)
      payment2 = create(:payment, person: person)

      expect(person.payments).to include(payment1, payment2)
    end

    it 'can have book of entries' do
      person = create(:person)
      contribution = create(:contribution, person: person)

      expect(person.contributions).to include(contribution)
    end

    it 'can have member number histories' do
      person = create(:person, member_number: '25U001')
      history = create(:member_number_history, person: person, member_number: '25U001')

      expect(person.member_number_histories).to include(history)
    end
  end

  describe 'scopes' do
    let!(:person_with_user) { create(:person, :with_user) }
    let!(:person_without_user) { create(:person) }
    let!(:person_with_active_membership) { create(:person, :with_active_membership) }
    let!(:person_with_expiring_membership) { create(:person, :with_expiring_membership) }
    let!(:person_with_expired_membership) { create(:person, :with_expired_membership) }
    let!(:person_without_membership) { create(:person, :without_membership) }

    it 'finds people with user accounts' do
      expect(Person.with_user_account).to include(person_with_user)
      expect(Person.with_user_account).not_to include(person_without_user)
    end

    it 'finds people without user accounts' do
      expect(Person.without_user_account).to include(person_without_user)
      expect(Person.without_user_account).not_to include(person_with_user)
    end

    it 'finds people with active memberships' do
      expect(Person.with_active_membership).to include(person_with_active_membership)
      expect(Person.with_active_membership).not_to include(person_without_membership)
    end

    it 'finds people with expiring memberships' do
      expect(Person.with_expiring_membership).to include(person_with_expiring_membership)
    end

    it 'finds people with expired memberships' do
      expect(Person.with_expired_membership).to include(person_with_expired_membership)
    end

    it 'finds people without memberships' do
      expect(Person.without_membership).to include(person_without_membership)
    end

    it 'searches by contact information' do
      person = create(:person, first_name: 'John', last_name: 'Doe', email: 'john@example.com')

      expect(Person.search_by_contact('John')).to include(person)
      expect(Person.search_by_contact('Doe')).to include(person)
      expect(Person.search_by_contact('john@example.com')).to include(person)
    end

    it 'filters by name' do
      person = create(:person, first_name: 'John', last_name: 'Doe')

      expect(Person.by_name('John')).to include(person)
      expect(Person.by_name('Doe')).to include(person)
    end

    it 'filters adults and minors' do
      adult = create(:person, :adult)
      minor = create(:person, :minor)

      expect(Person.adults).to include(adult)
      expect(Person.adults).not_to include(minor)
      expect(Person.minors).to include(minor)
      expect(Person.minors).not_to include(adult)
    end
  end

  describe '#full_name' do
    it 'returns first_name and last_name combined' do
      person = Person.new(first_name: 'John', last_name: 'Doe')
      expect(person.full_name).to eq('John Doe')
    end
  end

  describe '#formatted_member_number' do
    it "returns 'Non assigné' when no member number" do
      person = Person.new(member_number: nil)
      expect(person.formatted_member_number).to eq('Non assigné')
    end

    it 'formats member number when present' do
      person = Person.new(member_number: '25U001')
      allow(MemberNumbers).to receive(:parse).with('25U001').and_return({
                                                                                                  year: '2025', type: 'Basique', number: 1
                                                                                                })

      expect(person.formatted_member_number).to eq('2025 - Basique - #1')
    end
  end

  describe '#member_number_details' do
    it 'returns nil when no member number' do
      person = Person.new(member_number: nil)
      expect(person.member_number_details).to be_nil
    end

    it 'returns parsed member number details' do
      person = Person.new(member_number: '25U001')
      parsed_details = { year: '2025', type: 'Basique', number: 1 }
      allow(MemberNumbers).to receive(:parse).with('25U001').and_return(parsed_details)

      expect(person.member_number_details).to eq(parsed_details)
    end
  end

  describe '#has_user_account?' do
    it 'returns true when person has a user' do
      person = create(:person, :with_user)
      expect(person.has_user_account?).to be true
    end

    it 'returns false when person has no user' do
      person = create(:person)
      expect(person.has_user_account?).to be false
    end
  end

  describe '#current_membership' do
    it 'returns the current active membership' do
      person = create(:person)
      create(:membership, person: person, status: :inactive)
      current_membership = create(:membership, person: person, status: :active)

      expect(person.current_membership).to eq(current_membership)
    end

    it 'returns nil when no active membership' do
      person = create(:person)
      expect(person.current_membership).to be_nil
    end
  end

  describe '#most_recent_membership' do
    it 'returns nil when person has no memberships' do
      person = create(:person, :without_membership)
      expect(person.most_recent_membership).to be_nil
    end

    it 'returns the membership with the latest ended_at' do
      person = create(:person)
      create(:membership, person: person, membership_type: create(:membership_type, :basic),
                          started_at: 3.years.ago, ended_at: 2.years.ago, status: :inactive)
      newer = create(:membership, person: person, membership_type: create(:membership_type, :circus),
                                  started_at: 2.years.ago, ended_at: 1.week.ago, status: :expired)

      expect(person.most_recent_membership).to eq(newer)
    end
  end

  describe '#has_active_membership?' do
    it 'returns true when person has active membership' do
      person = create(:person, :with_active_membership)
      expect(person.has_active_membership?).to be true
    end

    it 'returns false when person has no active membership' do
      person = create(:person)
      expect(person.has_active_membership?).to be false
    end
  end

  describe '#can_buy_contribution_formulas?' do
    it 'returns true for circus members' do
      person = create(:person, :with_circus_membership)
      expect(person.can_buy_contribution_formulas?).to be true
    end

    it 'returns false for basic members' do
      person = create(:person, :with_basic_membership)
      expect(person.can_buy_contribution_formulas?).to be false
    end

    it 'returns false when no active membership' do
      person = create(:person, :without_membership)
      expect(person.can_buy_contribution_formulas?).to be false
    end
  end

  describe '.eligible_for_contribution_formulas' do
    it 'matches #can_buy_contribution_formulas? at the SQL level' do
      circus_person = create(:person, :with_circus_membership)
      basic_person = create(:person, :with_basic_membership)
      no_membership_person = create(:person, :without_membership)

      eligible = Person.eligible_for_contribution_formulas

      expect(eligible).to include(circus_person)
      expect(eligible).not_to include(basic_person, no_membership_person)
    end
  end

  describe '#change_member_number' do
    let(:person) { create(:person, member_number: '25U001') }

    before do
      allow(MemberNumbers).to receive(:generate).and_return('25C001')
    end

    it 'changes member number for circus type' do
      new_number = person.change_member_number('CIRQUE', 'Upgrade to circus')

      expect(new_number).to eq('25C001')
      expect(person.reload.member_number).to eq('25C001')
    end

    it 'creates member number history' do
      expect do
        person.change_member_number('CIRQUE', 'Upgrade to circus')
      end.to change(person.member_number_histories, :count).by(1)

      history = person.member_number_histories.last
      expect(history.member_number).to eq('25C001')
      expect(history.membership_type).to eq('Cirque')
      expect(history.notes).to eq('Upgrade to circus')
    end

    it 'returns false when no member number' do
      person.update!(member_number: nil, skip_membership_validation: true)
      result = person.change_member_number('CIRQUE')

      expect(result).to be false
    end
  end

  describe 'normalization' do
    it 'normalizes blank email to nil' do
      person = Person.new(first_name: 'John', last_name: 'Doe', email: '')
      person.valid?

      expect(person.email).to be_nil
    end
  end

  describe '#compute_minor_status (before_save)' do
    it 'sets is_minor to true when birth_date is less than 18 years ago' do
      person = create(:person, birth_date: 10.years.ago.to_date, is_minor: false)

      expect(person.reload.is_minor).to be true
    end

    it 'sets is_minor to false when birth_date is more than 18 years ago' do
      person = create(:person, birth_date: 20.years.ago.to_date, is_minor: true)

      expect(person.reload.is_minor).to be false
    end

    it 'sets is_minor to false on the exact 18th birthday' do
      person = create(:person, birth_date: 18.years.ago.to_date)

      expect(person.reload.is_minor).to be false
    end

    it 'does not override is_minor when birth_date is absent' do
      person = create(:person, birth_date: nil, is_minor: true)

      expect(person.reload.is_minor).to be true
    end

    it 'gives and takes back the reduced rate with the box when birth_date is absent' do
      person = create(:person, birth_date: nil, is_minor: true)
      expect(person).to have_attributes(reduced_rate_eligible: true, reduced_rate_reason: 'Mineur')

      person.update!(is_minor: false)
      expect(person).to have_attributes(reduced_rate_eligible: false, reduced_rate_reason: nil)
    end

    it 'updates is_minor when birth_date is changed' do
      person = create(:person, birth_date: 20.years.ago.to_date)
      expect(person.is_minor).to be false

      person.update!(birth_date: 10.years.ago.to_date)
      expect(person.is_minor).to be true
    end
  end

  describe '#safe_to_merge_with?' do
    let(:person) { create(:person) }
    let(:other_person) { create(:person) }

    it 'returns false when other_person is nil' do
      expect(person.safe_to_merge_with?(nil)).to be false
    end

    it 'returns false when merging with self' do
      expect(person.safe_to_merge_with?(person)).to be false
    end

    it 'returns true when both have no user' do
      expect(person.safe_to_merge_with?(other_person)).to be true
    end

    it 'returns true when only self has user' do
      create(:user, person: person)
      expect(person.safe_to_merge_with?(other_person)).to be true
    end

    it 'returns true when only other has user' do
      create(:user, person: other_person)
      expect(person.safe_to_merge_with?(other_person)).to be true
    end

    it 'returns true when both have same user' do
      user = create(:user, person: person)
      other_person.update(user: user)
      expect(person.safe_to_merge_with?(other_person)).to be true
    end

    it 'returns false when both have different users' do
      create(:user, person: person)
      create(:user, person: other_person)
      expect(person.safe_to_merge_with?(other_person)).to be false
    end
  end

  describe '#has_financial_data?' do
    it 'returns false when no payments and no active memberships' do
      person = create(:person)
      expect(person.has_financial_data?).to be false
    end

    it 'returns true when person has payments' do
      person = create(:person)
      create(:payment, person: person)
      expect(person.has_financial_data?).to be true
    end

    it 'returns true when person has active membership' do
      person = create(:person, :with_active_membership)
      expect(person.has_financial_data?).to be true
    end

    it 'returns false when person has inactive membership but no payments' do
      person = create(:person)
      create(:membership, person: person, status: :inactive)
      expect(person.has_financial_data?).to be false
    end
  end

  describe '#archive! and #restore!' do
    let(:person) { create(:person) }

    it 'archives person without financial data' do
      expect do
        person.archive!
      end.to change { person.reload.archived? }.from(false).to(true)
      expect(person.deleted_at).to be_present
    end

    it 'does not archive person with financial data' do
      create(:payment, person: person)
      expect do
        result = person.archive!
        expect(result).to be false
      end.not_to(change { person.reload.deleted_at })
    end

    it 'does not archive person with active membership' do
      create(:membership, person: person, status: :active)
      expect do
        result = person.archive!
        expect(result).to be false
      end.not_to(change { person.reload.deleted_at })
    end

    it 'restores archived person' do
      person.update(deleted_at: 1.day.ago)
      expect do
        person.restore!
      end.to change { person.reload.deleted_at }.to(nil)
    end

    it 'uses SoftDeletable concern' do
      expect(person).to respond_to(:archived?)
      expect(person).to respond_to(:archive!)
      expect(person).to respond_to(:restore!)
      expect(person).to respond_to(:can_be_archived?)
    end
  end

  describe 'scopes' do
    describe '.active' do
      it 'returns only non-archived persons' do
        active_person = create(:person)
        archived_person = create(:person, deleted_at: 1.day.ago)

        expect(Person.active).to include(active_person)
        expect(Person.active).not_to include(archived_person)
      end
    end

    describe '.archived' do
      it 'returns only archived persons' do
        active_person = create(:person)
        archived_person = create(:person, deleted_at: 1.day.ago)

        expect(Person.archived).not_to include(active_person)
        expect(Person.archived).to include(archived_person)
      end
    end

    describe '.with_expiring_membership' do
      it 'returns persons with membership expiring in next 30 days' do
        person1 = create(:person)
        person2 = create(:person)

        create(:membership, person: person1, status: :active, ended_at: 15.days.from_now)
        create(:membership, person: person2, status: :active, ended_at: 60.days.from_now)

        expect(Person.with_expiring_membership).to include(person1)
        expect(Person.with_expiring_membership).not_to include(person2)
      end
    end

    describe '.without_membership' do
      it 'returns persons with no memberships' do
        person_without = create(:person)
        person_with = create(:person, :with_active_membership)

        expect(Person.without_membership).to include(person_without)
        expect(Person.without_membership).not_to include(person_with)
      end
    end
  end

  describe 'adherent status (dates, not stored status)' do
    let(:membership_type) { create(:membership_type) }
    let!(:adherent) { create(:person) }
    let!(:expiring) { create(:person) }
    let!(:lapsed) { create(:person) }
    let!(:renewed) { create(:person) }
    let!(:never) { create(:person) }

    before do
      create(:membership, person: adherent, membership_type:)
      create(:membership, person: expiring, membership_type:, started_at: 11.months.ago, ended_at: 10.days.from_now)
      # Still "active" in the database: no job flips it to expired once ended_at is past.
      create(:membership, person: lapsed, membership_type:, status: :active, started_at: 2.years.ago, ended_at: 1.year.ago)
      create(:membership, person: renewed, membership_type:, status: :expired, started_at: 2.years.ago, ended_at: 1.year.ago)
      create(:membership, person: renewed, membership_type:)
    end

    it 'counts as adherents only people with an ongoing membership' do
      expect(Person.with_active_membership).to contain_exactly(adherent, expiring, renewed)
    end

    it 'lists everyone else as non adherents' do
      expect(Person.without_active_membership).to contain_exactly(lapsed, never)
    end

    it 'lists as expired only non adherents who already had a membership' do
      expect(Person.with_expired_membership).to contain_exactly(lapsed)
    end

    it 'lists expiring memberships among adherents' do
      expect(Person.with_expiring_membership).to contain_exactly(expiring)
    end

    it 'returns each person once even with several memberships' do
      expect(Person.with_active_membership.to_a.count(renewed)).to eq(1)
    end

    it 'gives each person one of the four badge states' do
      expect([ adherent, expiring, lapsed, never ].map(&:membership_status))
        .to eq(%i[ongoing expiring_soon expired none])
      expect(renewed.membership_status).to eq(:ongoing)
    end
  end

  describe '#membership_purchase_kind' do
    let(:basic) { create(:membership_type, :basic) }
    let(:circus) { create(:membership_type, :circus) }
    let(:person) { create(:person) }

    it 'is :new without an ongoing membership' do
      create(:membership, :expired, :past, person: person, membership_type: circus)

      expect(person.membership_purchase_kind(circus)).to eq(:new)
    end

    it 'is :upgrade from an ongoing Basic membership to Circus' do
      create(:membership, :active, :current, person: person, membership_type: basic)

      expect(person.membership_purchase_kind(circus)).to eq(:upgrade)
    end

    it 'is :renewal when the ongoing membership expires within 30 days' do
      create(:membership, :active, person: person, membership_type: circus, started_at: 11.months.ago, ended_at: 10.days.from_now)

      expect(person.membership_purchase_kind(circus)).to eq(:renewal)
    end

    it 'is nil once the membership that follows is already sold' do
      current = create(:membership, :active, person: person, membership_type: circus, started_at: 11.months.ago, ended_at: 10.days.from_now)
      create(:membership, :active, person: person, membership_type: circus, started_at: current.ended_at + 1.day, ended_at: current.ended_at + 1.year)

      expect(person.membership_purchase_kind(circus)).to be_nil
    end

    it 'is nil when the ongoing membership already covers the purchase' do
      create(:membership, :active, :current, person: person, membership_type: circus)

      expect(person.membership_purchase_kind(circus)).to be_nil
      expect(person.membership_purchase_kind(basic)).to be_nil
    end
  end
end
