# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261215210000_link_newsletter_subscribers_to_people")

RSpec.describe LinkNewsletterSubscribersToPeople do
  it "links an orphan subscription to the record with the same email and leaves everything else alone" do
    person = create(:person, email: "alice@example.test")
    orphan = NewsletterSubscriber.create!(email: "alice@example.test", subscribed: false)
    visitor = NewsletterSubscriber.create!(email: "visitor@example.test")

    ActiveRecord::Migration.suppress_messages { described_class.new.up }

    expect(orphan.reload).to have_attributes(person: person, subscribed: false)
    expect(visitor.reload.person).to be_nil
  end
end
