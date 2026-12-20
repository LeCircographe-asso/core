# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::RecentActivity do
  # Older than everything else: their own accounts close the list.
  let(:admin) { create(:user, :admin, created_at: 2.years.ago) }
  let(:volunteer) { create(:user, :volunteer, created_at: 2.years.ago) }

  def activity(user, **)
    described_class.new(user:, **).call
  end

  def kinds(user)
    activity(user).map(&:kind)
  end

  before do
    admin.person.update!(created_at: 2.years.ago)
    volunteer.person.update!(created_at: 2.years.ago)
    allow(FeatureFlag).to receive(:enabled?).and_call_original
    allow(FeatureFlag).to receive(:enabled?).with(:room_booking).and_return(true)
  end

  it "mixes every source, newest first" do
    create(:membership, created_at: 3.days.ago)
    create(:event, creator: admin, created_at: 1.day.ago)
    create(:contribution, person: create(:membership, created_at: 5.days.ago).person, created_at: 2.days.ago)
    create(:person, created_at: 4.days.ago)

    expect(kinds(volunteer).first(5)).to eq(%i[event contribution membership person membership])
  end

  it "keeps only the latest entries" do
    people = Array.new(4) { |i| create(:person, created_at: i.hours.ago) }

    expect(activity(admin, limit: 3).map(&:record)).to eq(people.first(3))
  end

  it "shows a person with a membership once, through the membership" do
    membership = create(:membership)

    entries = activity(volunteer).select { |entry| entry.record == membership.person }
    expect(entries.map(&:kind)).to eq([ :membership ])
    expect(entries.first.details).to eq(name: membership.membership_type.name)
  end

  it "shows a person with an account once: the account to an admin, the record to a volunteer" do
    person = create(:user).person

    expect(activity(admin).select { |entry| entry.record == person }.map(&:kind)).to eq([ :account ])
    expect(activity(volunteer).select { |entry| entry.record == person }.map(&:kind)).to eq([ :person ])
  end

  it "leaves out archived people, deleted accounts and stopped sales" do
    archived = create(:membership).person
    archived.update!(deleted_at: Time.current)
    deleted = create(:user, deleted: true, deleted_at: Time.current)
    stopped = create(:contribution, status: :inactive)
    create(:membership, :inactive, person: stopped.person)

    expect(activity(admin).map(&:record)).not_to include(archived, deleted.person, stopped.person)
  end

  it "shows room requests to admins only, and only while the feature is on" do
    create(:room_booking)

    expect(kinds(admin)).to include(:room_booking)
    expect(kinds(volunteer)).not_to include(:room_booking)

    allow(FeatureFlag).to receive(:enabled?).with(:room_booking).and_return(false)
    expect(kinds(admin)).not_to include(:room_booking)
  end

  it "sums an import up in one line for admins, and skips one that added nothing" do
    create(:membership_type, :circus, price_cents: 1000)
    csv = import_csv(import_csv_line,
                     import_csv_line(member_number: "25C002", last_name: "Martin", first_name: "Bob",
                                     phone: "0600000001", email: "bob@example.test"))
    run = create_import_run(csv, user: admin)
    2.times { |i| Imports::MemberImportService.new(import_run: i.zero? ? run : create_import_run(csv, user: admin)).call }

    imports = activity(admin).select { |entry| entry.kind == :import }
    expect(imports.map { |entry| [ entry.record, entry.details ] }).to eq([ [ run, { count: 2 } ] ])
    # The later import that added nothing must not use up the limit.
    expect(activity(admin, limit: 1).map(&:record)).to eq([ run ])
    expect(kinds(admin)).not_to include(:membership)
    expect(kinds(volunteer)).not_to include(:import, :membership)
  end
end
