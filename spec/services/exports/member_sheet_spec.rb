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
                      email: "bob@example.test", amount: "19,99", birth_date: "02/03/1985", payment_date: "11/08/2025")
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
