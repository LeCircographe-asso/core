# frozen_string_literal: true

require "rails_helper"

# What a contribution formula gives: how long, how many sessions, lendable or not.
RSpec.describe "Contribution terms" do
  include ActiveSupport::Testing::TimeHelpers

  let(:circus) { create(:membership_type, category: :circus) }

  def person = create(:membership, :active, :current, membership_type: circus).person

  def sell(formula, to: person)
    create(:contribution, person: to, contribution_formula: formula)
  end

  # Written on the code that knew only these four: they must never move.
  describe "the four original formulas" do
    let(:formulas) { %i[day trimester annual pack10].index_with { |key| create(:contribution_formula, key) } }

    it "gives the same end date and sessions" do
      monday = Date.new(2026, 1, 12)
      terms = formulas.transform_values { |formula| People::ContributionPayloadBuilder.call(formula, reference_date: monday) }

      expect(terms).to eq(
        day: { sessions_remaining: 1, expires_at: monday.end_of_day },
        trimester: { sessions_remaining: nil, expires_at: monday + 90.days },
        annual: { sessions_remaining: nil, expires_at: Date.new(2027, 1, 12) },
        pack10: { sessions_remaining: 10, expires_at: nil }
      )
    end

    it "allows the same changes of formula" do
      allowed = formulas.transform_values { |from| formulas.select { |_key, to| sell(from).upgradable_to?(to) }.keys }

      expect(allowed).to eq(day: [], trimester: %i[annual], annual: [], pack10: %i[trimester annual])
    end

    it "lends only the pack of 10" do
      friend = person

      expect(formulas.select { |_key, formula| sell(formula).lendable_to?(friend) }.keys).to eq(%i[pack10])
      expect(Contribution.lendable.map(&:contribution_formula)).to eq([ formulas[:pack10] ])
    end

    it "stays valid until the evening of the last day" do
      contributions = formulas.transform_values { |formula| sell(formula) }
      last_days = { day: Date.current, trimester: 90.days.from_now.to_date, annual: 1.year.from_now.to_date }

      last_days.each do |key, last_day|
        travel_to(last_day.in_time_zone.change(hour: 23, min: 30)) { expect(contributions[key].reload).not_to be_expired }
        travel_to((last_day + 1).in_time_zone.change(hour: 0, min: 30)) { expect(contributions[key].reload).to be_expired }
      end
      travel_to(5.years.from_now) { expect(contributions[:pack10].reload).not_to be_expired }
    end

    it "keeps no end date on a pack, so that every reading of its validity agrees" do
      pack = sell(formulas[:pack10])
      pack.update!(expires_at: 1.month.from_now)

      expect(pack.reload.expires_at).to be_nil
      travel_to(5.years.from_now) do
        expect(pack).to be_currently_active
        expect(Contribution.usable).to include(pack)
        expect(Contribution.currently_active).to include(pack)
      end
    end

    it "never gives back more sessions than bought" do
      limits = formulas.transform_values { |formula| sell(formula).tap(&:refund_session!).sessions_remaining }

      expect(limits).to eq(day: 1, trimester: nil, annual: nil, pack10: 10)
    end
  end

  describe "a formula an admin makes" do
    def formula(**terms)
      create(:contribution_formula, duration: nil, **terms)
    end

    it "runs date to date, for any number of days, months or years" do
      date = Date.new(2026, 1, 31)
      ends = [ [ 1, "month" ], [ 6, "month" ], [ 7, "day" ], [ 2, "year" ] ].map { |value, unit| formula(duration_value: value, duration_unit: unit).expires_at_from(date) }

      expect(ends).to eq([ Date.new(2026, 2, 28), Date.new(2026, 7, 31), Date.new(2026, 2, 7), Date.new(2028, 1, 31) ])
    end

    it "says what it gives" do
      expect(formula(duration_value: 1, duration_unit: "month").terms).to eq("Séances illimitées pendant 1 mois")
      expect(formula(sessions_count: 5).terms).to eq("5 séances, sans expiration")
      expect(formula(sessions_count: 5, duration_value: 3, duration_unit: "month").terms).to eq("5 séances, à utiliser en 3 mois")
      expect(create(:contribution_formula, :day).terms).to eq("1 séance, le jour même")
    end

    it "changes only to an unlimited and longer formula, never from a single session" do
      month = formula(duration_value: 1, duration_unit: "month")
      semester = formula(duration_value: 6, duration_unit: "month")
      five = formula(sessions_count: 5, duration_value: 3, duration_unit: "month")
      single = formula(sessions_count: 1, duration_value: 1, duration_unit: "month")
      all = [ month, semester, five, single ]

      expect(all.map { |from| all.select { |to| from.upgradable_to?(to) } }).to eq([ [ semester ], [], [ month, semester ], [] ])
    end

    it "treats 12 months as a year and 3 months as a trimester" do
      expect(formula(duration_value: 12, duration_unit: "month").length_in_days).to eq(create(:contribution_formula, :annual).length_in_days)
      expect(formula(duration_value: 3, duration_unit: "month").length_in_days).to eq(create(:contribution_formula, :trimester).length_in_days)
    end

    it "stops a pack on its last day, for its owner and for a friend" do
      friend = person
      pack = sell(formula(sessions_count: 5, lendable: true, duration_value: 1, duration_unit: "month"))
      expect([ pack.can_use?, pack.lendable_to?(friend) ]).to eq([ true, true ])

      travel_to(2.months.from_now) do
        expect([ pack.can_use?, pack.lendable_to?(friend) ]).to eq([ false, false ])
        expect(Contribution.lendable).to be_empty
      end
    end

    it "keeps a pack for its owner when it cannot be lent" do
      pack = sell(formula(sessions_count: 5))

      expect(pack.lendable_to?(person)).to be(false)
      expect { pack.use_session! }.to change(pack, :sessions_remaining).from(5).to(4)
    end

    it "gives a set-aside pack back only while it is still valid" do
      pack = sell(formula(sessions_count: 5, duration_value: 1, duration_unit: "month"))
      pack.suspend!(reason: "test")
      expect(Contribution.suspended_packs_to_return).to eq([ pack ])

      travel_to(2.months.from_now) { expect(Contribution.suspended_packs_to_return).to be_empty }
    end

    it "refuses a formula that never ends, or the loan of a single session" do
      endless = build(:contribution_formula, duration: nil)
      expect(endless).not_to be_valid
      expect(endless.errors.full_messages).to include("Indiquez une durée, un nombre de séances, ou les deux.")
      expect(build(:contribution_formula, duration: nil, sessions_count: 1, lendable: true)).not_to be_valid
    end
  end
end
