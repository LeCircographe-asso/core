# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::ReviewApp do
  include ActiveSupport::Testing::TimeHelpers

  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:sheet) { Intake::Sheet.new(dir.join("intake.csv")) }
  let(:app) do
    described_class.new(sheet:, scans: Intake::Scans.new(dir.join("scans")), export_path: dir.join("a_importer.csv"),
                        members: Intake::MembersFile.new(dir.join("adherents.csv")))
  end

  before do
    travel_to Time.zone.local(2026, 12, 20, 12)
    dir.join("scans").mkpath
    %w[330 331 332].each { |number| dir.join("scans/#{number}.png").write("image #{number}") }
    sheet.write([ intake_form("330", payment_method: nil), intake_form("331", uncertain_fields: "email", last_name: "<b>Nom</b>"), intake_form("332", payment_amount: nil) ])
  end

  after { dir.rmtree }

  def visit(path, host: "localhost:4747") = Rack::MockRequest.new(app).get(path, "HTTP_HOST" => host)

  def page(path = "/") = Nokogiri::HTML(visit(path).body)

  def send_form(path, host: "localhost:4747", **params)
    token = page.at_css("input[name=token]")["value"]
    Rack::MockRequest.new(app).post(path, "HTTP_HOST" => host, params: { token:, **params })
  end

  def form(number) = sheet.forms.find { |candidate| candidate["source_file"] == "#{number}.png" }

  it "shows the first form to read again: its scan, its fields and what to look at" do
    expect(page.css("nav.list a").map(&:text)).to eq([ "26C330 Nom330 Prenom", "26C331 <b>Nom</b> Prenom", "26C332 Nom332 Prenom" ])
    expect(page.at_css("input[name=last_name]")["value"]).to eq("Nom330")
    expect(page.at_css(".issues").text).to include("Mode de paiement")
    expect(page("/?name=331.png").at_css(".uncertain input")["name"]).to eq("email")
    expect(visit(page.at_css(".scan img")["src"]).body).to eq("image 330")
  end

  it "saves the corrections and goes on to the next form" do
    answer = send_form("/save", name: "330.png", last_name: " Corrigé ", payment_method: "Carte", status: "ok", decision: "save")

    expect(answer.location).to eq("/?name=331.png")
    expect(form("330").data).to include("last_name" => "Corrigé", "payment_method" => "CB", "reviewed" => "1", "email" => "fiche330@example.test")
    expect(form("330").state).to eq("ready")
  end

  it "stays on a form that the import would still refuse" do
    expect(send_form("/save", name: "330.png", city: "Blagnac", decision: "save").location).to eq("/?name=330.png&refused=1")
    expect(page("/?name=330.png&refused=1").at_css(".notice").text).to include("refuserait")
    expect(form("330")["city"]).to eq("Blagnac")
  end

  it "takes a proposed address or email only when its box is ticked and nobody typed another" do
    sheet.write(%w[330 331 332].map { |number| intake_form(number, email: "f#{number}@gmial.com", address: "3 chemin de la Gare") })
    official = Intake::AddressBook::Official.new(address: "3 chemin de la Save", postal_code: "31770", city: "Colomiers")
    book = instance_double(Intake::AddressBook, prepare: nil, tidy: nil, unknown?: false, suggestion: official)
    app = described_class.new(sheet:, scans: Intake::Scans.new(dir.join("scans")), export_path: dir.join("a_importer.csv"), addresses: book,
                              members: Intake::MembersFile.new(dir.join("adherents.csv")))
    allow(self).to receive(:app).and_return(app)
    expect(page.css(".proposal").map { |label| label.text.squish }).to eq([ "Utiliser : f330@gmail.com", "Utiliser : 3 chemin de la Save, 31770 Colomiers" ])

    ticked = { accept_address: "1", accept_email: "1", decision: "save" }
    send_form("/save", name: "330.png", address: "3 chemin de la Gare", email: "f330@gmial.com", **ticked)
    send_form("/save", name: "331.png", address: "4 rue Juste", email: "juste@example.test", **ticked)
    send_form("/save", name: "332.png", address: "3 chemin de la Gare", email: "f332@gmial.com", decision: "save")

    expect(sheet.forms.map { |form| form.data.values_at("email", "address", "postal_code") }).to eq([
      [ "f330@gmail.com", "3 chemin de la Save", "31770" ], [ "juste@example.test", "4 rue Juste", "31000" ], [ "f332@gmial.com", "3 chemin de la Gare", "31000" ]
    ])
    expect(sheet.forms.map(&:state)).to all(eq("ready"))
  end

  it "proposes the place of the page for a doubtful number, and what a known member already gave" do
    sheet.write([ intake_form("999", source_file: "scan 325 à 374.pdf p.004", last_name: "Durant", first_name: "Hugo", email: "hugo@example.test", address: nil) ])
    dir.join("adherents_2025.csv").write(import_csv(import_csv_line(first_name: "Hugo", last_name: "Durand", email: "hugo@example.test")))
    app = described_class.new(sheet:, scans: Intake::Scans.new(dir.join("scans")), export_path: dir.join("a_importer.csv"), people: Intake::KnownPeople.new(dir),
                              members: Intake::MembersFile.new(dir.join("adherents.csv")))
    allow(self).to receive(:app).and_return(app)
    expect(page.css(".proposal").map { |label| label.text.squish }).to eq([ "Déjà connu, reprendre : Nom : Durand", "Utiliser : 26C328" ])

    send_form("/save", name: "scan 325 à 374.pdf p.004", accept_person: "1", accept_membership_number: "1", decision: "save")

    expect(sheet.forms.sole.data).to include("membership_number" => "26C328", "last_name" => "Durand")
  end

  it "sets a page aside, then writes the file to import once everything is read" do
    send_form("/save", name: "330.png", decision: "aside")
    send_form("/save", name: "331.png", decision: "save")
    send_form("/save", name: "332.png", payment_amount: "10", decision: "save")
    expect(page.at_css(".empty h2").text).to eq("Plus aucune fiche à relire")

    expect(send_form("/export").body).to include("2 fiches écrites")
    expect(dir.join("a_importer.csv").read).to match(/26C331.*26C332/m)
  end

  it "opens an empty form beside the same scan for another person on the sheet" do
    answer = send_form("/add", name: "330.png", last_name: "Corrigé")

    expect(answer.location).to eq("/?#{{ name: '330.png #2' }.to_query}")
    expect(form("330").data).to include("last_name" => "Corrigé", "reviewed" => nil)
    expect(visit(page(answer.location).at_css(".scan img")["src"]).body).to eq("image 330")
    expect(page(answer.location).at_css("input[name=last_name]")["value"]).to be_nil

    send_form("/add", name: "330.png #2")
    expect(sheet.forms.pluck("source_file")).to eq([ "330.png", "330.png #2", "330.png #3", "331.png", "332.png" ])
    expect(sheet.forms.second.state).to eq("todo")
  end

  it "answers this computer's browser only, and never another website" do
    expect(visit("/", host: "evil.example:4747").status).to eq(403)
    expect(send_form("/save", host: "evil.example:4747", name: "330.png").status).to eq(403)
    expect(send_form("/save", token: "wrong", name: "330.png", last_name: "X").status).to eq(403)
    expect(form("330")["last_name"]).to eq("Nom330")
    expect(visit("/")["cache-control"]).to eq("no-store")
  end

  it "serves the scans and nothing else" do
    expect(visit("/scan?name=../intake.csv").status).to eq(404)
    expect(visit("/scan?name=intake.csv").status).to eq(404)
    expect(visit("/elsewhere").status).to eq(404)
  end
end
