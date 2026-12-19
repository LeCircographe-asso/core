# frozen_string_literal: true

require "rails_helper"

RSpec.describe BroadcastsRecentActivity do
  def signal_dashboards
    have_broadcasted_to("admin:dashboard").with(a_string_including('action="reload_frame"', 'target="recent-activity"')).at_least(:once)
  end

  it "sends a signal that carries no content" do
    expect { described_class.signal }.to have_broadcasted_to("admin:dashboard")
      .with('<turbo-stream action="reload_frame" target="recent-activity"><template></template></turbo-stream>')
  end

  it "signals each kind of activity when it is created" do
    admin = create(:user, :admin)
    person = create(:person)

    expect { create(:person) }.to signal_dashboards
    expect { create(:membership, person:) }.to signal_dashboards
    expect { create(:contribution, person:) }.to signal_dashboards
    expect { create(:user, person:) }.to signal_dashboards
    expect { create(:event, creator: admin) }.to signal_dashboards
    expect { create(:room_booking) }.to signal_dashboards
  end

  it "signals a stopped sale, an archived person, a renamed or deleted event and a finished import" do
    admin = create(:user, :admin)
    event = create(:event, creator: admin)
    membership = create(:membership)
    run = create_import_run(import_csv(import_csv_line), user: admin)

    expect { membership.update!(status: :inactive) }.to signal_dashboards
    expect { membership.person.update!(deleted_at: Time.current) }.to signal_dashboards
    expect { event.update!(name: "Nouveau nom") }.to signal_dashboards
    expect { event.destroy! }.to signal_dashboards
    expect { run.update!(status: :completed) }.to signal_dashboards
  end

  it "signals a renamed price and an import line settled afterwards" do
    contribution = create(:contribution)
    run = create_import_run(import_csv(import_csv_line), user: create(:user, :admin))
    row = run.import_rows.create!(line_number: 2, status: :conflict)

    expect { create(:membership_type).update!(name: "Adhésion Cirque Solidaire") }.to signal_dashboards
    expect { contribution.contribution_formula.update!(name: "Carnet de 12") }.to signal_dashboards
    expect { row.update!(status: :attached) }.to signal_dashboards
  end

  it "stays quiet when nothing the panel shows has changed" do
    contribution = create(:contribution)
    event = create(:event, creator: create(:user, :admin))

    expect { event.update!(capacity: 50) }.not_to signal_dashboards
    expect { contribution.update!(sessions_remaining: 5) }.not_to signal_dashboards
  end
end
