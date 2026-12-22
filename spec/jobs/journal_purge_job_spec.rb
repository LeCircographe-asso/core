# frozen_string_literal: true

require "rails_helper"

RSpec.describe JournalPurgeJob do
  it "purges the journal entries past the retention period" do
    JournalEntry.create!(event: "payment.created", created_at: 3.years.ago)

    expect { described_class.perform_now }.to change(JournalEntry, :count).by(-1)
  end
end
