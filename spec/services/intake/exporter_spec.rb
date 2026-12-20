# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Exporter do
  include ActiveSupport::Testing::TimeHelpers

  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:path) { dir.join("a_importer.csv") }
  let(:members) { Intake::MembersFile.new(dir.join("adherents.csv")) }

  before { travel_to Time.zone.local(2026, 12, 20, 12) }
  after { dir.rmtree }

  def export(*forms) = described_class.new(forms, path:, members:).call

  def lines = CSV.parse(path.read.delete_prefix("\uFEFF"), headers: true)

  def ready(number = "330", **fields) = intake_form(number, status: "ok", **fields)

  it "writes the columns of the spreadsheet, in its formats, with the line kept in advance for the number" do
    dir.join("adherents.csv").write(import_csv("330,26C330,,,,,,,,,,,,,,,,,,"))
    export(ready(form_date: "2026-03-10", phone: "+33 6 00 00 03 30"))

    expect(path.read.delete_prefix("\uFEFF").lines.first.chomp).to eq(ImportCsvHelpers::IMPORT_CSV_HEADER)
    expect(lines.sole.to_h).to include("N°" => "330", "N° adhérent" => "26C330", "CP" => "31000", "Ville" => "Toulouse", "Montant" => "10",
                                       "Méthode" => "Espèces", "Date paiement" => "10/03/2026", "Téléphone" => "'+33 6 00 00 03 30")
  end

  it "keeps only the Circus forms that are ok, or doubtful but reviewed, in the order of their numbers" do
    written = export(ready("340"), ready("331", status: "warn"), ready("332", status: "warn", reviewed: "1"), ready("335", status: "error", reviewed: "1"),
                     ready("333", status: "known", reviewed: "1"), ready("26U001", reviewed: "1"), ready("334", status: nil), ready("336", reviewed: "non"))

    expect(written.map(&:number)).to eq(%w[26C332 26C340])
    expect(lines["N° adhérent"]).to eq(%w[26C332 26C340])
  end

  it "gives a file that the members' import of the admin takes as it is, once" do
    create(:membership_type, :circus, price_cents: 1000)
    export(ready(phone: "+33 6 00 00 03 30", emergency_contact_name: "Contact Test", newsletter: "oui"), ready("331", birth_date: nil, payment_method: "inconnu"))

    reports = Array.new(2) do
      run = create_import_run(path.read, user: User.first || create(:user, :admin))
      Imports::MemberImportService.new(import_run: run).call
      run.import_rows.reload.map(&:status)
    end

    expect(reports).to eq([ %w[created created], %w[duplicate duplicate] ])
    person = Person.find_by!(member_number: "26C330")
    expect(person).to have_attributes(full_name: "Prenom Nom330", phone: "+33 6 00 00 03 30", emergency_contact_name: "Contact Test")
    expect(person.memberships.sole.started_at).to eq(Date.new(2026, 3, 10))
    expect(person.payments.sole).to have_attributes(total_cents: 1000, payment_method: "cash")
  end
end
