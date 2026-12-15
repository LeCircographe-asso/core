# frozen_string_literal: true

require 'rails_helper'

RSpec.describe User, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  describe 'basic functionality' do
    it 'can be created' do
      user = User.new(email: 'test@example.com')
      expect(user).to be_present
    end
  end

  describe 'date scopes (using created_at via Dateable)' do
    include ActiveSupport::Testing::TimeHelpers

    around do |example|
      travel_to(Time.zone.local(2026, 4, 29, 12, 0, 0)) { example.run }
    end

    let!(:today_user) { create(:user, created_at: Date.current.beginning_of_day + 12.hours) }
    let!(:this_week_user) { create(:user, created_at: Date.current.beginning_of_week.beginning_of_day + 12.hours) }
    let!(:last_week_user) do
      create(:user, created_at: (Date.current.beginning_of_week - 1.day).beginning_of_day + 12.hours)
    end

    describe '.today' do
      it 'returns only users created today' do
        expect(User.today).to include(today_user)
        expect(User.today).not_to include(this_week_user, last_week_user)
      end
    end

    describe '.this_week' do
      it 'returns users created this week' do
        this_week = User.this_week
        expect(this_week).to include(today_user, this_week_user)
        expect(this_week).not_to include(last_week_user)
      end
    end

    describe '.this_month' do
      it 'returns users created this month' do
        this_month = User.this_month
        expect(this_month).to include(today_user, this_week_user)
        # last_week_user should be included if it's in the same month
        if last_week_user.created_at.to_date.month == Date.current.month
          expect(this_month).to include(last_week_user)
        else
          expect(this_month).not_to include(last_week_user)
        end
      end
    end
  end

  describe 'Dateable instance methods' do
    let(:user) { create(:user, created_at: Date.current.beginning_of_day + 14.hours) }

    describe '#today?' do
      it 'returns true for user created today' do
        expect(user.today?(:created_at)).to be true
      end

      it 'returns false for user created yesterday' do
        old_user = create(:user, created_at: Date.yesterday.beginning_of_day + 14.hours)
        expect(old_user.today?(:created_at)).to be false
      end
    end

    describe '#this_week?' do
      it 'returns true for user created this week' do
        expect(user.this_week?(:created_at)).to be true
      end
    end

    describe '#this_month?' do
      it 'returns true for user created this month' do
        expect(user.this_month?(:created_at)).to be true
      end
    end

    describe '#formatted_date' do
      it 'formats created_at date' do
        formatted = user.formatted_date(:created_at)
        expect(formatted).to match(%r{\d{2}/\d{2}/\d{4}})
      end
    end
  end

  describe 'DDD vocabulary naming' do
    let(:person) { create(:person) }
    let(:user) { create(:user, person: person) }

    describe '#subordinate_roles' do
      it 'returns subordinate roles for an admin' do
        user.update!(system_role: :admin)
        expect(user.subordinate_roles).to match_array(%w[volunteer no_role])
      end
    end

    describe '#can_change_role_of?' do
      let(:super_admin) { create(:user, :super_admin) }
      let(:admin) { create(:user, :admin) }
      let(:volunteer) { create(:user, :volunteer) }
      let(:no_role) { create(:user) }

      it 'lets a super_admin change the role of admins, volunteers and web visitors' do
        expect([ admin, volunteer, no_role ].map { |u| super_admin.can_change_role_of?(u) }).to all(be(true))
      end

      it 'never lets anyone change the role of a super_admin, including another super_admin' do
        other_super_admin = create(:user, :super_admin)

        expect(super_admin.can_change_role_of?(other_super_admin)).to be(false)
        expect(admin.can_change_role_of?(super_admin)).to be(false)
      end

      it 'lets an admin change only strictly lower roles' do
        expect(admin.can_change_role_of?(volunteer)).to be(true)
        expect(admin.can_change_role_of?(no_role)).to be(true)
        expect(admin.can_change_role_of?(create(:user, :admin))).to be(false)
      end

      it 'never allows changing your own role' do
        expect(super_admin.can_change_role_of?(super_admin)).to be(false)
        expect(admin.can_change_role_of?(admin)).to be(false)
      end

      it 'gives volunteers and web visitors no role management at all' do
        expect(volunteer.can_change_role_of?(no_role)).to be(false)
        expect(no_role.can_change_role_of?(create(:user))).to be(false)
      end
    end

    describe '#active_membership?' do
      it 'returns false when person has no active membership' do
        expect(user.active_membership?).to be false
      end
    end
  end

  describe "email format" do
    it "rejects an email_address without a valid format" do
      user = build(:user, email_address: "not-an-email")
      expect(user).not_to be_valid
      expect(user.errors[:email_address]).to be_present
    end
  end

  describe "email identity consistency" do
    it "blocks a user email already used by another person record" do
      create(:person, email: "another.person@example.com")
      user = build(:user, email_address: "another.person@example.com")

      expect(user).not_to be_valid
      expect(user.errors[:email_address]).to include("est déjà celui d'une autre fiche")
    end

    it "allows a user email when it matches their own person email" do
      person = create(:person, email: "linked.identity@example.com")
      user = build(:user, person: person, email_address: "linked.identity@example.com")

      expect(user).to be_valid
    end
  end

  # Régression : lancé hors requête (rake circographe:create_super_admin, console), l'URL de
  # réinitialisation levait « Missing host to link to » et annulait toute la création du compte.
  describe "#welcome_send for an admin-created account" do
    it "builds the password URL with the mailer host, without any request" do
      user = create(:user, system_role: "admin", created_by_admin: true)
      mail = instance_double(ActionMailer::MessageDelivery, deliver_later: true)
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
      allow(UserMailer).to receive(:welcome_by_admin).and_return(mail)

      expect { user.welcome_send }.not_to raise_error
      expect(UserMailer).to have_received(:welcome_by_admin)
        .with(user, %r{\Ahttps?://example\.com/passwords/.+/edit})
    end

    it "sends a link that still works a week later, not an hour" do
      user = create(:user, system_role: "admin", created_by_admin: true)
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
      allow(UserMailer).to receive(:welcome_by_admin).and_return(instance_double(ActionMailer::MessageDelivery, deliver_later: true))
      user.welcome_send
      token = nil
      expect(UserMailer).to have_received(:welcome_by_admin) { |_, url| token = url[%r{/passwords/(.+)/edit}, 1] }

      travel(6.days) { expect(User.find_by_token_for(:account_setup, token)).to eq(user) }
      travel(8.days) { expect(User.find_by_token_for(:account_setup, token)).to be_nil }
    end
  end

  describe "password reset link" do
    let(:user) { create(:user) }

    it "lasts an hour, as the email says" do
      token = user.generate_token_for(:password_reset)

      travel(59.minutes) { expect(User.find_by_token_for(:password_reset, token)).to eq(user) }
      travel(61.minutes) { expect(User.find_by_token_for(:password_reset, token)).to be_nil }
    end

    it "dies when the login email changes, since it went to the old address" do
      token = user.generate_token_for(:password_reset)

      user.update!(email_address: "elsewhere-#{user.id}@example.com")

      expect(User.find_by_token_for(:password_reset, token)).to be_nil
    end
  end

  it "refuses a password made of spaces, or longer than bcrypt reads" do
    user = build(:user, password: " " * 12, password_confirmation: " " * 12)
    expect(user).not_to be_valid
    expect(user.errors).to be_added(:password, :blank)

    user = build(:user, password: "é" * 40, password_confirmation: "é" * 40)
    expect(user).not_to be_valid
    expect(user.errors.full_messages.to_sentence).to include("72 caractères")
  end

  describe "common passwords" do
    it "refuses a new password among the most leaked ones, whatever the case" do
      user = build(:user, password: "AzertyUiop123", password_confirmation: "AzertyUiop123")

      expect(user).not_to be_valid
      expect(user.errors.details[:password]).to include(error: :too_common)
    end

    it "still lets an existing account with such a password sign in and be saved" do
      user = create(:user)
      user.update_columns(password_digest: BCrypt::Password.create("azertyuiop123")) # rubocop:disable Rails/SkipsModelValidations

      reloaded = User.find(user.id)
      expect(reloaded.authenticate("azertyuiop123")).to eq(reloaded)
      expect(reloaded).to be_valid
    end
  end
end
