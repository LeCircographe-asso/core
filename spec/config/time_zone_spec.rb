# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Application time zone" do
  include ActiveSupport::Testing::TimeHelpers

  let(:paris) { ActiveSupport::TimeZone["Europe/Paris"] }

  it "runs on Paris time" do
    expect(Time.zone.tzinfo.name).to eq("Europe/Paris")
    expect(SolidQueue.time_zone).to eq("Europe/Paris")
  end

  it "uses the Paris day just after midnight" do
    travel_to(Time.utc(2026, 12, 1, 23, 30)) { expect(Date.current).to eq(Date.new(2026, 12, 2)) }
  end

  it "stores a typed event time as Paris time" do
    expect(Event.new(date: "2026-07-14T20:00").date.utc).to eq(Time.utc(2026, 7, 14, 18))
  end

  # Le serveur tourne en UTC, les postes de dev à Paris : le résultat ne doit pas en dépendre.
  %w[UTC America/New_York Europe/Paris].each do |machine_zone|
    context "when the machine runs on #{machine_zone}" do
      around do |example|
        previous = ENV.fetch("TZ", nil)
        ENV["TZ"] = machine_zone
        example.run
      ensure
        ENV["TZ"] = previous
      end

      it "reads the typed time of a new attendance list as Paris time" do
        result = AttendanceListManagement::AttendanceListCreator.new(
          name: "Répétition", list_type: "training", start_date: "2026-07-14T20:00", created_by_id: create(:user, :admin).id
        ).call

        expect(result.attendance_list.reload).to have_attributes(
          start_date: paris.local(2026, 7, 14, 20), end_date: paris.local(2026, 7, 14, 23, 59, 59)
        )
      end

      it "reads the typed time of an edited attendance list as Paris time" do
        list = create(:attendance_list, start_date: paris.local(2026, 7, 1, 18), end_date: paris.local(2026, 7, 14, 23))
        AttendanceListManagement::AttendanceListUpdater.new(
          attendance_list_id: list.id, start_date: "2026-07-14T20:00", updated_by_id: create(:user, :admin).id
        ).call

        expect(list.reload.start_date).to eq(paris.local(2026, 7, 14, 20))
      end
    end
  end

  describe "the last day of a yearly contribution" do
    let(:contribution) do
      create(:contribution, contribution_formula: create(:contribution_formula, :annual), expires_at: Date.new(2027, 1, 1))
    end

    it "counts in full, on the model and in the scopes" do
      travel_to paris.local(2027, 1, 1, 23, 30) do
        expect(contribution).not_to be_expired
        expect(contribution).to be_currently_active
        expect(Contribution.currently_active).to include(contribution)
        expect(Contribution.usable).to include(contribution)
        expect(Contribution.expired_by_date).not_to include(contribution)
      end
    end

    it "is over right after midnight" do
      travel_to paris.local(2027, 1, 2, 0, 10) do
        expect(contribution).to be_expired
        expect(contribution).not_to be_currently_active
        expect(Contribution.currently_active).not_to include(contribution)
        expect(Contribution.usable).not_to include(contribution)
        expect(Contribution.expired_by_date).to include(contribution)
      end
    end
  end
end
