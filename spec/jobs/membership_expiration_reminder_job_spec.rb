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

    context "avec une adhésion expirant dans 29 jours" do
      let!(:membership) { create(:membership, person: person, ended_at: 29.days.from_now.to_date, status: :active) }

      it "n'envoie pas d'email" do
        expect { described_class.perform_now }
          .not_to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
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

    context "avec des notifications activées", :push_notifications do
      let!(:membership) { create(:membership, person: person, ended_at: 30.days.from_now.to_date, status: :active) }
      let!(:device) { create(:push_subscription, user: user) }

      it "prévient aussi l'appareil, en plus de l'email" do
        expect { described_class.perform_now }
          .to have_enqueued_mail(UserMailer, :membership_expiration_reminder)
          .and have_enqueued_job(PushNotificationJob).once.with(device, hash_including(path: "/mon-compte", body: include(I18n.l(membership.ended_at, format: :long))))
      end

      it "part à la même heure que l'email, jamais le week-end" do
        travel_to(Time.zone.local(2026, 12, 19, 8)) # a Saturday
        membership.update!(ended_at: 30.days.from_now.to_date)
        described_class.perform_now

        sendings = %w[ActionMailer::MailDeliveryJob PushNotificationJob]
        times = enqueued_jobs.select { |job| sendings.include?(job["job_class"]) }.map { |job| Time.zone.parse(job["scheduled_at"]) }
        expect(times.size).to eq(2)
        expect(times.uniq.size).to eq(1)
        expect(times.first).to be_between(Time.zone.local(2026, 12, 21, 9), Time.zone.local(2026, 12, 21, 18))
      end

      it "part tout de suite avec l'email quand on essaie à la main" do
        described_class.perform_now(immediately: true)

        expect(enqueued_jobs.select { |job| job["job_class"] == "PushNotificationJob" }.pluck("scheduled_at")).to eq([ nil ])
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
