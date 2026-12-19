# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::PeopleReview do
  let(:admin) { create(:user, :admin) }
  let!(:circus_type) { create(:membership_type, category: :circus, price_cents: 1000, effective_until: nil) }

  def issues_for(person)
    entry = described_class.new.call.entries.find { |candidate| candidate.person == person }
    entry ? entry.issues.map(&:key) : []
  end

  def import!(**)
    run = create_import_run(import_csv(import_csv_line(**)), user: admin)
    Imports::MemberImportService.new(import_run: run).call
    run.import_rows.sole
  end

  it "leaves out a complete record" do
    expect(issues_for(import!.person)).to be_empty
  end

  it "lists birth dates that are missing or impossible when the record was created" do
    baby = create(:person, birth_date: 1.year.ago.to_date)
    unknown = create(:person)
    unknown.update_column(:birth_date, nil) # rubocop:disable Rails/SkipsModelValidations

    expect(issues_for(baby)).to include(:birth_date_implausible)
    expect(issues_for(unknown)).not_to include(:birth_date_missing)

    create(:membership, person: unknown, membership_type: circus_type)
    expect(issues_for(unknown)).to include(:birth_date_missing)
  end

  it "lists a minor until the emergency contact is complete" do
    child = create(:person, birth_date: 10.years.ago.to_date, emergency_contact_name: "Paul", emergency_contact_phone: nil)
    expect(issues_for(child)).to eq([ :minor_without_contact ])

    child.update!(emergency_contact_phone: "0655555555")
    expect(issues_for(child)).to be_empty
  end

  it "lists someone nobody can reach" do
    person = create(:person, email: nil, phone: nil, emergency_contact_phone: nil)

    expect(issues_for(person)).to include(:no_contact)
  end

  it "lists a circus membership without a received payment" do
    person = create(:person)
    create(:membership, person:, membership_type: circus_type, started_at: Date.new(2026, 3, 1), ended_at: Date.new(2027, 3, 1))

    expect(issues_for(person)).to include(:membership_without_payment)
  end

  it "leaves out a sale cancelled with its payment" do
    create(:membership, person: (person = create(:person)), membership_type: circus_type, status: :inactive)

    expect(issues_for(person)).to be_empty
  end

  it "lists a payment an older import guessed as cash, until someone corrects it" do
    row = import!
    row.update!(data: row.data.merge("payment_method" => "Autre")) # what an import from before the check left behind
    expect(issues_for(row.person)).to eq([ :import_method_unknown ])

    row.person.payments.sole.update!(payment_method: :card)
    expect(issues_for(row.person)).to be_empty
  end
end
