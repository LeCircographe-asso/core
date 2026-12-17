# frozen_string_literal: true

require "rails_helper"

# The live dashboard (admin:dashboard) must hear about a new record, not only about later changes.
RSpec.describe BroadcastsDashboardStats, type: :model do
  let(:stream) { "admin:dashboard" }

  it "broadcasts when a membership is created, changed and deleted" do
    membership = build(:membership, :active).tap { |record| record.person.save! }
    expect { membership.save! }.to have_broadcasted_to(stream).at_least(:once)
    expect { membership.update!(status: :expired) }.to have_broadcasted_to(stream).at_least(:once)
    expect { membership.destroy }.to have_broadcasted_to(stream).at_least(:once)
  end

  it "broadcasts when a contribution is created and changed" do
    contribution = build(:contribution, :active).tap { |record| record.person.save! }
    expect { contribution.save! }.to have_broadcasted_to(stream).at_least(:once)
    expect { contribution.update!(status: :expired) }.to have_broadcasted_to(stream).at_least(:once)
  end

  it "broadcasts when a payment is created and changed" do
    payment = build(:payment, :success).tap { |record| record.person.save! }
    expect { payment.save! }.to have_broadcasted_to(stream).at_least(:once)
    expect { payment.update!(total_cents: payment.total_cents + 100) }.to have_broadcasted_to(stream).at_least(:once)
  end

  it "stays quiet on an update that does not touch the figures" do
    payment = create(:payment, :success).reload

    expect { payment.update!(updated_at: 1.minute.from_now) }.not_to have_broadcasted_to(stream)
  end

  it "still refreshes the dashboard when the person is purged with their membership" do
    membership = create(:membership, :active)

    expect { People::Purger.new(person_ids: [ membership.person_id ], confirm: true).call }
      .to have_broadcasted_to(stream).at_least(:once)
  end
end
