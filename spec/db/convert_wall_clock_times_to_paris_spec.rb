# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261202230000_convert_wall_clock_times_to_paris")

RSpec.describe ConvertWallClockTimesToParis do
  let(:paris) { ActiveSupport::TimeZone["Europe/Paris"] }
  let(:formula) { create(:contribution_formula, :annual) }
  let(:day_formula) { create(:contribution_formula, :day).tap { |day| connection.execute("UPDATE contribution_formulas SET duration = 0 WHERE id = #{day.id}") } }
  let(:connection) { ActiveRecord::Base.connection }

  # Colonne présente quand cette migration tourne, supprimée depuis (0 = journée, 2 = annuel).
  # La transaction du test la retire.
  before { connection.execute("ALTER TABLE contribution_formulas ADD COLUMN duration integer DEFAULT 2") }
  # Le modèle, lui, la garderait en mémoire : les tests suivants écriraient dans une colonne disparue.
  after { ContributionFormula.reset_column_information }

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages { described_class.new.public_send(direction) }
  end

  # Écrit la valeur brute telle que l'ancienne application (en UTC) l'a stockée.
  def store(record, values)
    record.update_columns(values) # rubocop:disable Rails/SkipsModelValidations
    record
  end

  def old_contribution(formula, values)
    store(create(:contribution, contribution_formula: formula), values)
  end

  it "keeps the displayed time of events, in winter and in summer" do
    winter = store(create(:event), date: Time.utc(2026, 12, 2, 20), ends_at: Time.utc(2026, 12, 2, 22))
    summer = store(create(:event), date: Time.utc(2026, 7, 14, 20), ends_at: nil)

    migrate(:up)

    expect(winter.reload).to have_attributes(date: paris.local(2026, 12, 2, 20), ends_at: paris.local(2026, 12, 2, 22))
    expect(summer.reload).to have_attributes(date: paris.local(2026, 7, 14, 20), ends_at: nil)
  end

  it "keeps attendance lists on their day" do
    list = store(create(:attendance_list), start_date: Time.utc(2026, 12, 2, 23, 15), end_date: Time.utc(2026, 12, 2, 23, 59, 59))

    migrate(:up)

    expect(list.reload).to have_attributes(start_date: paris.local(2026, 12, 2, 23, 15), end_date: paris.local(2026, 12, 2, 23, 59, 59))
  end

  it "keeps the expiration day of contributions" do
    contribution = old_contribution(formula, expires_at: Time.utc(2027, 1, 1))

    migrate(:up)

    expect(contribution.reload.expires_at).to eq(paris.local(2027, 1, 1))
  end

  it "leaves contributions without a day boundary or without expiration alone" do
    instant = old_contribution(formula, expires_at: Time.utc(2027, 1, 1, 9, 30))
    pack = create(:contribution, contribution_formula: create(:contribution_formula, :pack10), expires_at: nil)

    migrate(:up)

    expect(instant.reload.expires_at).to eq(Time.utc(2027, 1, 1, 9, 30))
    expect(pack.reload.expires_at).to be_nil
  end

  it "keeps day passes valid, even bought between midnight and 1 am" do
    evening = old_contribution(day_formula, purchased_at: Time.utc(2026, 11, 26, 20, 46), expires_at: Time.utc(2026, 11, 26, 23, 59, 59))
    night = old_contribution(day_formula, purchased_at: Time.utc(2026, 11, 26, 23, 30), expires_at: Time.utc(2026, 11, 26, 23, 59, 59))

    migrate(:up)

    expect(evening.reload).to have_attributes(expires_at: paris.local(2026, 11, 26, 23, 59, 59), valid?: true)
    expect(night.reload).to have_attributes(expires_at: paris.local(2026, 11, 27, 23, 59, 59), valid?: true)
  end

  it "does not touch automatic timestamps" do
    event = store(create(:event), updated_at: Time.utc(2026, 1, 1, 12))

    expect { migrate(:up) }.not_to(change { event.reload.slice(:created_at, :updated_at) })
  end

  it "can be undone" do
    event = store(create(:event), date: Time.utc(2026, 7, 14, 20, 0, 0, 123_456))
    night = old_contribution(day_formula, purchased_at: Time.utc(2026, 11, 26, 23, 30), expires_at: Time.utc(2026, 11, 26, 23, 59, 59))
    yearly = old_contribution(formula, expires_at: Time.utc(2027, 7, 1))

    migrate(:up)

    expect { migrate(:down) }.to change { event.reload.date.utc }.to(Time.utc(2026, 7, 14, 20, 0, 0, 123_456))
    expect(night.reload.expires_at).to eq(Time.utc(2026, 11, 26, 23, 59, 59))
    expect(yearly.reload.expires_at).to eq(Time.utc(2027, 7, 1))
  end
end
