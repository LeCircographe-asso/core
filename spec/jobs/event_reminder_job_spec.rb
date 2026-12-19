# frozen_string_literal: true

require "rails_helper"

RSpec.describe EventReminderJob, :push_notifications do
  let(:event) { create(:event, name: "Stage de jonglage", status: :published, date: Date.tomorrow.in_time_zone + 19.hours + 30.minutes, location: "Grande salle") }
  let(:interested) { create(:push_subscription) }

  before { EventInterest.create!(user: interested.user, event:) }

  it "reminds the accounts that liked the event, the day before" do
    create(:push_subscription) # did not like it

    expect { described_class.perform_now }.to have_enqueued_job(PushNotificationJob).once
      .with(interested, title: "Stage de jonglage", body: "C'est demain à 19h30 · Grande salle", path: "/events/#{event.to_param}")
  end

  it "says nothing about a draft, nor about an event of another day" do
    event.update!(status: :draft)
    expect { described_class.perform_now }.not_to have_enqueued_job(PushNotificationJob)

    event.update!(status: :published, date: 2.days.from_now)
    expect { described_class.perform_now }.not_to have_enqueued_job(PushNotificationJob)
  end

  it "is scheduled every day on staging and production" do
    recurring = YAML.load_file(Rails.root.join("config/recurring.yml"))

    expect(recurring.values_at("staging", "production")).to all(include("event_reminder" => include("class" => described_class.name)))
  end
end
