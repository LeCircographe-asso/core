# frozen_string_literal: true

require "rails_helper"

RSpec.describe MembershipExpirationReminderJob, type: :job do
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  let(:person) { create(:person) }
  let!(:user)  { create(:user, person: person) }

  describe "when the reminders leave" do
    def planned_times(now, **options)
      travel_to(now)
      people = create_list(:person, 8)
      people.each { |member| create(:membership, person: member, started_at: 11.months.ago.to_date, ended_at: 30.days.from_now.to_date, status: :active) }
      described_class.perform_now(**options)
      enqueued_jobs.select { |job| job["job_class"] == "ActionMailer::MailDeliveryJob" }
                   .map { |job| job["scheduled_at"] && Time.zone.parse(job["scheduled_at"]) }
    end

    it "spreads them over the working hours of the day" do
      times = planned_times(Time.zone.local(2026, 12, 16, 8))

      expect(times.uniq.size).to eq(8)
      expect(times).to all(be_between(Time.zone.local(2026, 12, 16, 9), Time.zone.local(2026, 12, 16, 18)))
    end

    it "never plans one in the past when the job runs late" do
      times = planned_times(Time.zone.local(2026, 12, 16, 17, 30))

      expect(times).to all(be_between(Time.zone.local(2026, 12, 16, 17, 30), Time.zone.local(2026, 12, 16, 18)))
    end

    it "waits for the next working day in the evening and at the weekend" do
      monday = Time.zone.local(2026, 12, 21, 9)..Time.zone.local(2026, 12, 21, 18)

      expect(planned_times(Time.zone.local(2026, 12, 18, 19))).to all(be_between(monday.begin, monday.end))
      clear_enqueued_jobs
      expect(planned_times(Time.zone.local(2026, 12, 19, 8))).to all(be_between(monday.begin, monday.end))
    end

    it "can send them at once, to try them by hand" do
      expect(planned_times(Time.zone.local(2026, 12, 19, 8), immediately: true)).to eq([ nil ] * 8)
    end
  end

  describe "#perform" do
    context "avec une adhésion active expirant dans 30 jours" do
      let!(:membership) { create(:membership, person: person, ended_at: 30.days.from_now.to_date, status: :active) }

      it "envoie un email de rappel" do
        expect { described_class.perform_now }
          .to have_enqueued_mail(UserMailer, :membership_expiration_reminder).with(membership)
      end
    end

    context "avec une adhésion expirant dans 29 jours, jamais rappelée (jour raté)" do
      let!(:membership) { create(:membership, person: person, ended_at: 29.days.from_now.to_date, status: :active) }

      it "rattrape le rappel, une seule fois" do
        expect { described_class.perform_now }.to have_enqueued_mail(UserMailer, :membership_expiration_reminder).with(membership)
        expect(membership.reload.expiration_reminder_sent_at).to be_present
        expect { described_class.perform_now }.not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
      end
    end

    context "avec une adhésion expirant dans 31 jours" do
      let!(:membership) { create(:membership, person: person, ended_at: 31.days.from_now.to_date, status: :active) }

      it "n'envoie pas d'email" do
        expect { described_class.perform_now }.not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
      end
    end

    context "avec une adhésion déjà renouvelée" do
      let!(:membership) { create(:membership, person: person, ended_at: 20.days.from_now.to_date, status: :active) }

      before { create(:membership, person: person, started_at: 21.days.from_now.to_date, ended_at: 386.days.from_now.to_date, status: :active) }

      it "n'envoie pas d'email" do
        expect { described_class.perform_now }.not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
      end
    end

    context "quand les rappels ne sont pas encore ouverts (production, équipe seulement)" do
      let!(:membership) { create(:membership, person: person, ended_at: 20.days.from_now.to_date, status: :active) }

      around do |example|
        Rails.application.config.x.mail_audience_guard = true
        example.run
      ensure
        Rails.application.config.x.mail_audience_guard = nil
      end

      it "n'envoie rien et ne marque rien, puis rattrape à l'ouverture" do
        expect { described_class.perform_now }.not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
        expect(membership.reload.expiration_reminder_sent_at).to be_nil

        FeatureFlag.switch!(:membership_reminder_emails, enabled: true, by: create(:user, :super_admin))
        expect { described_class.perform_now }.to have_enqueued_mail(UserMailer, :membership_expiration_reminder).with(membership)
      end
    end

    context "avec une adhésion inactive expirant dans 30 jours" do
      let!(:membership) { create(:membership, person: person, ended_at: 30.days.from_now.to_date, status: :expired) }

      it "n'envoie pas d'email" do
        expect { described_class.perform_now }
          .not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
      end
    end

    context "avec plusieurs adhésions actives expirant dans 30 jours" do
      let(:person2) { create(:person) }
      let!(:user2)  { create(:user, person: person2) }
      let!(:membership1) { create(:membership, person: person,  ended_at: 30.days.from_now.to_date, status: :active) }
      let!(:membership2) { create(:membership, person: person2, ended_at: 30.days.from_now.to_date, status: :active) }

      it "envoie un email par adhésion" do
        expect { described_class.perform_now }
          .to have_enqueued_mail(UserMailer, :membership_expiration_reminder).exactly(2).times
      end
    end

    context "avec un adhérent sans compte web" do
      let(:member_without_account) { create(:person) }
      let!(:membership) { create(:membership, person: member_without_account, ended_at: 30.days.from_now.to_date, status: :active) }

      it "envoie quand même le rappel à la personne" do
        perform_enqueued_jobs { described_class.perform_now }

        expect(ActionMailer::Base.deliveries.map(&:to)).to include([ member_without_account.email ])
      end
    end

    context "avec un adhérent sans email" do
      let!(:membership) { create(:membership, person: person, ended_at: 30.days.from_now.to_date, status: :active) }

      before { person.update!(email: nil) }

      it "n'envoie pas d'email" do
        expect { described_class.perform_now }
          .not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
      end
    end

    context "sans adhésion concernée" do
      it "n'envoie aucun email" do
        expect { described_class.perform_now }
          .not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
      end
    end
  end
end
