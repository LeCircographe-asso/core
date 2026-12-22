# frozen_string_literal: true

require "rails_helper"

RSpec.describe MailAudienceGuard do
  let(:super_admin) { create(:user, :super_admin) }
  let(:admin) { create(:user, :admin) }
  let(:member) { create(:user) }

  def guard(mail)
    message = mail.message
    [ described_class.delivering_email(message), message ]
  end

  def switch_on(flag) = FeatureFlag.switch!(flag, enabled: true, by: super_admin)

  context "when nothing is switched on: the team only" do
    it "stops an email to a member" do
      outcome, message = guard(PasswordsMailer.reset(member))

      expect(outcome).to eq(:suppressed)
      expect(message.perform_deliveries).to be(false)
      expect(message.to).to be_blank
    end

    it "stops an email to a volunteer and to a closed admin account" do
      closed = create(:user, :admin, deleted: true, deleted_at: 1.day.ago)

      expect(guard(PasswordsMailer.reset(create(:user, :volunteer))).first).to eq(:suppressed)
      expect(guard(PasswordsMailer.reset(closed)).first).to eq(:suppressed)
    end

    it "delivers an email to an admin and to a super admin" do
      expect(guard(PasswordsMailer.reset(admin)).first).to eq(:delivered)
      expect(guard(PasswordsMailer.reset(super_admin)).first).to eq(:delivered)
    end

    it "delivers to the association's inbox" do
      message = Mail.new(to: AssociationProfile.email, from: "noreply@example.org", body: "x")

      expect(described_class.delivering_email(message)).to eq(:delivered)
    end

    it "keeps the team and removes the others in a shared email" do
      message = Mail.new(to: [ admin.email_address, "someone@example.org" ], from: "noreply@example.org", body: "x")

      expect(described_class.delivering_email(message)).to eq(:filtered)
      expect(message.to).to eq([ admin.email_address ])
    end

    it "stops the membership reminder" do
      membership = create(:membership, person: member.person, ended_at: 20.days.from_now.to_date)

      expect(guard(UserMailer.membership_expiration_reminder(membership)).first).to eq(:suppressed)
    end
  end

  context "when membership reminders are switched on" do
    before { switch_on(:membership_reminder_emails) }

    it "delivers the reminder to a member, and still stops the other emails" do
      membership = create(:membership, person: member.person, ended_at: 20.days.from_now.to_date)

      expect(guard(UserMailer.membership_expiration_reminder(membership)).first).to eq(:delivered)
      expect(guard(PasswordsMailer.reset(member)).first).to eq(:suppressed)
    end
  end

  context "when emails are open to everyone" do
    before { switch_on(:member_emails) }

    it "delivers every email" do
      outcome, message = guard(PasswordsMailer.reset(member))

      expect(outcome).to eq(:delivered)
      expect(message.to).to eq([ member.email_address ])
    end
  end

  it "is installed in production only" do
    expect(Rails.root.join("config/environments/production.rb").read).to include('interceptors = %w[MailAudienceGuard]')
    expect(ActionMailer::Base.delivery_interceptors).not_to include(described_class) if ActionMailer::Base.respond_to?(:delivery_interceptors)
  end
end
