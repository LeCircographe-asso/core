# frozen_string_literal: true

require "rails_helper"

RSpec.describe Exports::MemberSheet do
  let!(:admin) { create(:user, :admin) }
  let!(:circus_type) { create(:membership_type, category: :circus, price_cents: 1000, effective_until: nil) }

  def run_import(csv)
    run = create_import_run(csv, user: admin)
    Imports::MemberImportService.new(import_run: run).call
    run.reload
  end

  def sheet_lines(export = described_class.new)
    export.to_csv.delete_prefix(Exports::Base::BOM).lines.map(&:chomp)
  end

  it "gives back an imported spreadsheet, line for line" do
    lines = [
      import_csv_line,
      import_csv_line(member_number: "25C002", last_name: "Martin", first_name: "Bob", phone: "0611111111",
                      email: "bob@example.test", amount: "19,99", birth_date: "02/03/1985", payment_date: "11/08/2025",
                      emergency_contact: [ "Paul Martin", "0655555555" ], reduced_rate_reason: "RSA")
    ]
    run_import(import_csv(*lines))

    parse = ->(text) { CSV.parse(text).map { |row| row.map(&:presence) } }
    expected = parse.call(import_csv(*lines))
    expected.last[0] = "2" # the helper numbers every line 1
    expect(parse.call(sheet_lines.join("\n"))).to eq(expected)
  end

  it "re-imports into the same base without writing anything: known numbers are skipped" do
    run_import(import_csv(import_csv_line))

    expect { run_import(described_class.new.to_csv) }.not_to change(Person, :count)

    expect(ImportRun.last.import_rows.pluck(:status)).to eq(%w[duplicate])
  end

  it "keeps a phone starting with + through export and re-import" do
    run_import(import_csv(import_csv_line(phone: "+33600000000")))
    csv = described_class.new.to_csv
    expect(csv).to include("'+33600000000")

    row = Imports::MemberRow.from_csv(CSV.parse(csv.delete_prefix(Exports::Base::BOM), headers: true).first)

    expect(row.phone).to eq("+33600000000")
  end

  it "leaves out a cancelled payment: it was not received" do
    run_import(import_csv(import_csv_line))
    Payment.sole.update!(status: :cancel)

    row = CSV.parse(sheet_lines.join("\n"), headers: true).sole

    expect(row.values_at("Montant", "Méthode", "Date paiement")).to eq([ nil, nil, nil ])
  end

  it "keeps an offered membership offered, at its rate, through export and re-import" do
    person = create(:person, member_number: "25C010")
    membership = create(:membership, person:, membership_type: circus_type, started_at: Date.new(2025, 9, 1), ended_at: Date.new(2026, 9, 1))
    result = People::PaymentRecorder.new(person:, recorded_by_id: admin.id, payment_method: "offered", offer_reason: "Bénévole",
                                         total_cents: 0, payment_lines: [ { item_type: "Membership", item_id: membership.id, amount_cents: 0 } ]).call
    expect(result).to be_success
    result.payment.update_column(:created_at, Date.new(2025, 9, 1)) # rubocop:disable Rails/SkipsModelValidations -- paid in the number's year
    csv = described_class.new.to_csv
    row = CSV.parse(csv.delete_prefix(Exports::Base::BOM), headers: true).sole
    expect(row.values_at("Montant", "Méthode")).to eq(%w[10 Offert])

    # Same row in an empty base: another number, name and contacts stand in for it here.
    line = row.fields
    line[1, 3] = %w[25C011 Martin Bob]
    line[8, 2] = [ nil, nil ]
    run_import(import_csv(CSV.generate_line(line, row_sep: "")))

    imported = Person.find_by!(member_number: "25C011")
    expect(imported.memberships.sole.membership_type).to eq(circus_type)
    expect(imported.payments.sole).to have_attributes(payment_method: "offered", total_cents: 0, offer_reason: "Import CSV")
  end

  it "writes the Circus number of the year, not a Basic one from before an upgrade" do
    person = create(:person, member_number: "25C004")
    person.member_number_histories.create!(member_number: "25U001", membership_type: "Basique", year: 2025, assigned_at: Date.new(2025, 3, 1))
    person.member_number_histories.create!(member_number: "25C004", membership_type: "Cirque", year: 2025, assigned_at: Date.new(2025, 6, 1))
    create(:membership, person:, membership_type: circus_type, started_at: Date.new(2025, 6, 1), ended_at: Date.new(2026, 6, 1), status: :expired)

    expect(CSV.parse(sheet_lines.join("\n"), headers: true).sole["N° adhérent"]).to eq("25C004")
  end

  it "writes the current Circus number when the year holds a replaced one too" do
    person = create(:person, member_number: "25C009")
    { "25C001" => [ 3, Date.new(2025, 4, 1) ], "25U002" => [ 4, Date.new(2025, 5, 1) ], "25C009" => [ 5, nil ] }.each do |number, (month, replaced_at)|
      person.member_number_histories.create!(member_number: number, membership_type: number[2] == "C" ? "Cirque" : "Basique",
                                             year: 2025, assigned_at: Date.new(2025, month, 1), replaced_at:)
    end
    create(:membership, person:, membership_type: circus_type, started_at: Date.new(2025, 3, 1), ended_at: Date.new(2026, 3, 1), status: :expired)

    expect(CSV.parse(sheet_lines.join("\n"), headers: true).sole["N° adhérent"]).to eq("25C009")
  end

  it "writes the number of the membership's year and leaves out other categories and pending memberships" do
    person = create(:person, member_number: "26C007")
    person.member_number_histories.create!(member_number: "25C003", membership_type: "Cirque", year: 2025, assigned_at: Date.new(2025, 9, 1))
    create(:membership, person:, membership_type: circus_type, started_at: Date.new(2025, 9, 1), ended_at: Date.new(2026, 9, 1), status: :expired)
    create(:membership, person:, membership_type: circus_type, started_at: Date.new(2026, 9, 2), ended_at: Date.new(2027, 9, 2), status: :pending)
    basic = create(:membership_type, category: :basic, price_cents: 100, effective_until: nil)
    create(:membership, person: create(:person), membership_type: basic, started_at: Date.new(2026, 1, 5), ended_at: Date.new(2027, 1, 5))

    rows = CSV.parse(sheet_lines.join("\n"), headers: true)

    expect(rows.pluck("N° adhérent")).to eq(%w[25C003])
  end
end
