# frozen_string_literal: true

require "rails_helper"

RSpec.describe MailAudienceGuard, type: :request do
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
      outcome, message = guard(UserMailer.welcome_email(member))

      expect(outcome).to eq(:suppressed)
      expect(message.perform_deliveries).to be(false)
      expect(message.to).to be_blank
    end

    it "stops an email to a closed team account" do
      closed = create(:user, :admin, deleted: true, deleted_at: 1.day.ago)

      expect(guard(UserMailer.welcome_email(closed)).first).to eq(:suppressed)
    end

    it "delivers an email to a volunteer, an admin and a super admin" do
      expect(guard(UserMailer.welcome_email(create(:user, :volunteer))).first).to eq(:delivered)
      expect(guard(UserMailer.welcome_email(admin)).first).to eq(:delivered)
      expect(guard(UserMailer.welcome_email(super_admin)).first).to eq(:delivered)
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

    # Decision of 2026-12-22: what a person asks for to get into their own account always leaves.
    it "delivers the access emails to a member: activation link, password link" do
      expect(guard(PasswordsMailer.reset(member)).first).to eq(:delivered)
      expect(guard(PasswordsMailer.account_closed(member)).first).to eq(:delivered)
      expect(guard(AccountActivationMailer.invite(create(:person, email: "papier@example.com"))).first).to eq(:delivered)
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
      expect(guard(UserMailer.welcome_email(member)).first).to eq(:suppressed)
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

  describe "where it applies" do
    around do |example|
      Rails.application.config.x.mail_audience_guard = true
      example.run
    ensure
      Rails.application.config.x.mail_audience_guard = nil
    end

    it "is installed in production and rehearsed on staging, before the staging guard" do
      expect(Rails.root.join("config/environments/production.rb").read).to include('interceptors = %w[MailAudienceGuard]')
      expect(Rails.root.join("config/environments/staging.rb").read).to include('interceptors = %w[MailAudienceGuard StagingMailGuard]')
    end

    it "tells the admin that members receive nothing, and hides the public newsletter form" do
      login_admin = create(:user, :admin)
      expect(described_class).to be_team_only

      get root_path
      expect(response.body).not_to include(newsletter_signup_path)
      expect(response.body).to include(I18n.t("views.shared.footer.newsletter_soon"))

      expect { post newsletter_signup_path, params: { user: { email_address: "lea@example.com" } } }
        .to not_change(NewsletterSubscriber, :count).and not_have_enqueued_mail(NewsletterMailer)

      login_as(login_admin)
      get admin_dashboard_index_path
      expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.mail_audience.team_only"))

      switch_on(:member_emails)
      get admin_dashboard_index_path
      expect(response.body).not_to include(I18n.t("admin.mail_audience.team_only"))
    end
  end

  it "holds nothing back where it is not installed" do
    expect(described_class).not_to be_team_only
    expect(described_class.membership_reminders_open?).to be(true)
  end
end
