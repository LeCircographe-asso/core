# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Event, type: :model do
  let(:creator) { create(:user) }
  let(:event) { create(:event, creator: creator) }
  let(:person) { create(:person) }

  describe 'associations' do
    it { should belong_to(:creator).class_name('User') }
    it { should have_many(:event_interests).dependent(:destroy) }
  end

  describe 'validations' do
    it 'validates presence of name' do
      event = build(:event, name: nil)
      expect(event).not_to be_valid
      expect(event.errors[:name]).to include(I18n.t('errors.messages.blank'))
    end

    it 'validates presence of date' do
      event = build(:event, date: nil)
      expect(event).not_to be_valid
      expect(event.errors[:date]).to include(I18n.t('errors.messages.blank'))
    end

    it 'validates presence of category' do
      event = build(:event, category: nil)
      expect(event).not_to be_valid
      expect(event.errors[:category]).to include(I18n.t('errors.messages.blank'))
    end
  end

  describe 'enums' do
    it 'defines category enum' do
      expect(Event.categories).to eq({
                                       'show' => 0,
                                       'workshop' => 1,
                                       'volunteering' => 2,
                                       'other' => 3
                                     })
    end

    it 'can be created with show category' do
      event = create(:event, :show)
      expect(event.show?).to be true
    end

    it 'can be created with workshop category' do
      event = create(:event, :workshop)
      expect(event.workshop?).to be true
    end

    it 'can be created with volunteering category' do
      event = create(:event, :volunteering)
      expect(event.volunteering?).to be true
    end

    it 'can be created with other category' do
      event = create(:event, :other)
      expect(event.other?).to be true
    end
  end

  describe 'scopes' do
    let!(:upcoming_event) { create(:event, :upcoming) }
    let!(:past_event) { create(:event, :past) }

    describe '.upcoming' do
      it 'returns only future events' do
        expect(Event.upcoming).to include(upcoming_event)
        expect(Event.upcoming).not_to include(past_event)
      end
    end

    describe 'an event in progress' do
      include ActiveSupport::Testing::TimeHelpers

      it 'stays upcoming until its end time' do
        travel_to Time.zone.local(2026, 5, 9, 20, 0) do
          running = create(:event, date: 1.hour.ago, ends_at: 1.hour.from_now)
          finished = create(:event, date: 3.hours.ago, ends_at: 1.hour.ago)

          expect(Event.upcoming.where(id: [ running, finished ])).to contain_exactly(running)
          expect(Event.past.where(id: [ running, finished ])).to contain_exactly(finished)
        end
      end

      it 'counts the whole day when there is no end time' do
        travel_to Time.zone.local(2026, 5, 9, 20, 0) do
          today = create(:event, date: 5.hours.ago, ends_at: nil)
          yesterday = create(:event, date: 1.day.ago, ends_at: nil)

          expect(Event.upcoming.where(id: [ today, yesterday ])).to contain_exactly(today)
          expect(Event.past.where(id: [ today, yesterday ])).to contain_exactly(yesterday)
        end
      end
    end

    describe '.past' do
      it 'returns only past events' do
        expect(Event.past).to include(past_event)
        expect(Event.past).not_to include(upcoming_event)
      end
    end

    describe '.by_date' do
      it 'orders events by date' do
        events = Event.by_date
        dates = events.pluck(:date)
        expect(dates).to eq(dates.sort)
      end
    end

    describe 'date scopes' do
      include ActiveSupport::Testing::TimeHelpers

      # Mercredi figé : évite les flakies (lundi = début de semaine vs « aujourd’hui », CI, fuseaux).
      around do |example|
        travel_to(Time.zone.local(2026, 4, 29, 12, 0, 0)) { example.run }
      end

      let(:creator1) { create(:user) }
      let(:creator2) { create(:user) }
      let(:creator3) { create(:user) }

      let!(:today_event) { create(:event, creator: creator1, date: Date.current.beginning_of_day + 12.hours) }
      let!(:this_week_event) { create(:event, creator: creator2, date: Date.current.beginning_of_week.beginning_of_day + 12.hours) }
      let!(:last_week_event) do
        create(:event, creator: creator3, date: (Date.current.beginning_of_week - 1.day).beginning_of_day + 12.hours)
      end

      describe '.today' do
        it "returns only today's events" do
          expect(Event.today).to include(today_event)
          expect(Event.today).not_to include(this_week_event, last_week_event)
        end
      end

      describe '.this_week' do
        it 'returns events from this week' do
          this_week = Event.this_week
          expect(this_week).to include(today_event, this_week_event)
          expect(this_week).not_to include(last_week_event)
        end
      end

      describe '.this_month' do
        it 'returns events from this month' do
          this_month = Event.this_month
          expect(this_month).to include(today_event, this_week_event)
          # last_week_event should be included if it's in the same month
          if last_week_event.date.to_date.month == Date.current.month
            expect(this_month).to include(last_week_event)
          else
            expect(this_month).not_to include(last_week_event)
          end
        end
      end
    end
  end

  describe '#title' do
    it 'aliases name' do
      expect(build(:event, name: 'Test Event').title).to eq('Test Event')
    end
  end

  describe '#excerpt' do
    it 'prefers the summary' do
      event = build(:event, summary: 'Short hook', description: 'Long text')

      expect(event.excerpt).to eq('Short hook')
    end

    it 'is empty without summary nor description' do
      expect(create(:event, summary: nil, description: nil).excerpt).to eq('')
    end

    it 'falls back to the plain text of the description, truncated' do
      event = create(:event, summary: nil, description: "<p>#{'word ' * 60}</p>")

      expect(event.excerpt.length).to be <= Event::SUMMARY_MAX_LENGTH
      expect(event.excerpt).to start_with('word word')
    end
  end

  describe 'prices' do
    it 'reads blank euros as free and converts amounts to cents' do
      event = build(:event, price_euros: '12,50', reduced_price_euros: '')

      expect(event).to have_attributes(price_cents: 1250, reduced_price_cents: nil, price_euros: '12.50')
      expect(build(:event, price_euros: '')).to be_free
    end
  end

  describe 'event details validations' do
    it 'requires a full price above the reduced one' do
      expect(build(:event, price_cents: nil, reduced_price_cents: 500)).not_to be_valid
      expect(build(:event, price_cents: 500, reduced_price_cents: 700)).not_to be_valid
      expect(build(:event, price_cents: 1000, reduced_price_cents: 700)).to be_valid
    end

    it 'requires the end after the start' do
      event = build(:event, date: 2.days.from_now, ends_at: 1.day.from_now)

      expect(event).not_to be_valid
      expect(event.errors).to include(:ends_at)
    end

    it 'only accepts an https ticketing link' do
      expect(build(:event, ticketing_url: 'http://example.org/billets')).not_to be_valid
      expect(build(:event, ticketing_url: ' https://www.helloasso.com/associations/x/evenements/y ')).to be_valid
    end

    it 'requires a positive capacity and a summary of at most 160 characters' do
      expect(build(:event, capacity: 0)).not_to be_valid
      expect(build(:event, summary: 'a' * 161)).not_to be_valid
    end
  end

  describe "attendance on the day" do
    let(:event) { create(:event, date: 2.days.ago.change(hour: 18), ends_at: 1.day.ago.change(hour: 12)) }

    it "finds the events of a day, over several days too" do
      expect((-3..0).map { |offset| described_class.on_day(Date.current + offset).include?(event) }).to eq([ false, true, true, false ])
    end

    it "dates a late entry on the last day, and today during the event" do
      expect(event.attendance_date).to eq(1.day.ago.to_date)
      expect(build(:event, date: Time.current.beginning_of_day, ends_at: 2.days.from_now).attendance_date).to eq(Date.current)
    end

    it "has a single list, kept when the event is deleted" do
      list = event.attendance_list!

      expect(described_class.find(event.id).attendance_list!).to eq(list)
      event.destroy!
      expect(list.reload.event_id).to be_nil
    end
  end
end
