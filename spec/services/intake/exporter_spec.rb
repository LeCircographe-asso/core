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

  def lines = CSV.parse(path.read, headers: true)

  def ready(number = "330", **fields) = intake_form(number, status: "ok", **fields)

  it "writes a line the way the spreadsheet of 2026 does" do
    export(ready(first_name: "JEAN-PAUL", email: "jp@example.test", phone: "0600000330", occupation: "Artisan", payment_method: "carte", payment_amount: "10 €",
                 image_rights: "oui", newsletter: "non", reduced_rate_reason: "RSA", emergency_contact_name: "Anne Test", emergency_contact_phone: "0611111111", pass_product: "carnet de 10"))

    expect(path.binread.force_encoding("UTF-8")).to eq(<<~CSV.gsub("\n", "\r\n"))
      N° adhérent,N° adhérent fiche,Nom,Prénom,Date de naissance,Adresse,Code postal,Ville,Téléphone,Email,Profession,Spécialité,Droit à l'image,Newsletter,S'investir dans le projet,Montant payé,Type de paiement,Date,Remarques,Motif tarif réduit
      330,26C330,NOM330,Jean-Paul,1990-01-01,1 rue Test,31000,TOULOUSE,06 00 00 03 30,JP@EXAMPLE.TEST,Artisan,,Oui,Non,,10,CB,2026-03-10,"Contact d'urgence : Anne Test, 06 11 11 11 11 ; Cotisation écrite : carnet de 10",RSA
    CSV
  end

  it "follows the headers of the spreadsheet at hand, and its line for a number kept in advance" do
    dir.join("adherents.csv").write("#{described_class::HEADERS.join(',')},Autre colonne\n12,26C330,,,,,,,,,,,,,,,,,,\n")
    export(ready(phone: "+32 470 00 03 30"))

    expect(lines.headers).to eq([ *described_class::HEADERS, "Autre colonne", "Motif tarif réduit" ])
    expect(lines.sole.to_h).to include("N° adhérent" => "12", "Téléphone" => "'+32 470 00 03 30", "Autre colonne" => nil)
  end

  it "writes every reason of the form in the words of the app, and nothing else" do
    reasons = [ *Intake::PrintedForm::REASONS.keys, "Chômage" ]
    export(*reasons.each_with_index.map { |reason, index| ready((330 + index).to_s, reduced_rate_reason: reason) })

    expect(lines["Motif tarif réduit"]).to eq([ "Mineur", "RSA", "Situation Handicap", "Étudiant", nil ])
  end

  it "keeps only the Circus forms that are ok, or doubtful but reviewed, in the order of their numbers" do
    written = export(ready("340"), ready("331", status: "warn"), ready("332", status: "warn", reviewed: "1"), ready("335", status: "error", reviewed: "1"),
                     ready("333", status: "known", reviewed: "1"), ready("26U001", reviewed: "1"), ready("334", status: nil), ready("336", reviewed: "non"))

    expect(written.map(&:number)).to eq(%w[26C332 26C340])
    expect(lines["N° adhérent fiche"]).to eq(%w[26C332 26C340])
  end

  it "gives a file that the members' import of the admin takes as it is, once" do
    create(:membership_type, :circus, price_cents: 1000)
    export(ready(phone: "+32 470 00 03 30", newsletter: "oui", reduced_rate_reason: "Étudiant"), ready("331", birth_date: nil, payment_method: "inconnu"))

    reports = Array.new(2) do
      run = create_import_run(path.read, user: User.first || create(:user, :admin))
      Imports::MemberImportService.new(import_run: run).call
      run.import_rows.reload.map(&:status)
    end

    expect(reports).to eq([ %w[created created], %w[duplicate duplicate] ])
    person = Person.find_by!(member_number: "26C330")
    expect(person).to have_attributes(full_name: "Prenom NOM330", phone: "+32 470 00 03 30", email: "fiche330@example.test", town: "TOULOUSE", reduced_rate_reason: "Étudiant")
    expect(person.memberships.sole.started_at).to eq(Date.new(2026, 3, 10))
    expect(person.payments.sole).to have_attributes(total_cents: 1000, payment_method: "cash")
  end
end
