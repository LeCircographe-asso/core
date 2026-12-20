# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Extraction do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:sheet) { Intake::Sheet.new(dir.join("intake.csv")) }
  let(:http) { instance_double(Net::HTTP, :open_timeout= => nil, :read_timeout= => nil) }
  let(:answer) do
    { "membership_number" => "325", "first_name" => "Alice", "phone" => "+33 6 00 00 00 00", "email" => "null",
      "tickets_used" => [ "12/03/2026", "x" ], "uncertain_fields" => [ "email" ], "newsletter" => "OK", "image_rights" => "Non coché", "tick_boxes" => 9 }
  end

  before do
    dir.join("scans").mkpath
    %w[a.png b.JPG c.jpeg notes.txt].each { |name| dir.join("scans", name).write("fake image #{name}") }
    allow(Net::HTTP).to receive(:new).and_return(http)
    allow(http).to receive(:start).and_yield(http)
    reply(200, answer.to_json)
  end

  after do
    dir.rmtree
    Vips.block("VipsForeignLoadPdf", true)
  end

  def reply(code, content)
    body = { message: { content: } }.to_json
    allow(http).to receive(:request).and_return(instance_double(Net::HTTPResponse, code: code.to_s, body:))
  end

  def extract(**options) = described_class.new(scans_dir: dir.join("scans"), sheet:, **options).call

  it "asks the local model only, without a proxy, with the JSON schema" do
    extract(limit: 1)

    expect(Net::HTTP).to have_received(:new).with("localhost", 11_434, nil).twice
    asked = []
    expect(http).to have_received(:request).twice do |request|
      body = JSON.parse(request.body)
      expect(request.path).to eq("/api/chat")
      expect(Base64.decode64(body.dig("messages", 0, "images", 0))).to eq("fake image a.png")
      asked << body["format"]["required"]
    end
    expect(asked).to eq([ Intake::Form::FIELDS - %w[handwritten], %w[tick_boxes] ])
  end

  it "fills the sheet, which survives a round trip and stays private" do
    expect(extract).to have_attributes(read: 3, failed: 0, remaining: 0, unsupported: 1)

    expect(sheet.forms.pluck("source_file")).to eq(%w[a.png b.JPG c.jpeg])
    expect(sheet.forms.first.data).to include("phone" => "+33 6 00 00 00 00", "email" => nil, "tickets_used" => "12/03/2026 | x", "uncertain_fields" => "email",
                                                 "newsletter" => "oui", "image_rights" => "non")
    expect(dir.join("intake.csv").stat.mode.to_s(8)).to end_with("600")
  end

  it "recognizes a sheet written entirely by hand: it has no box to tick" do
    extract(limit: 1)
    reply(200, answer.merge("tick_boxes" => 0).to_json)
    extract(limit: 1)

    expect(sheet.forms.pluck("handwritten")).to eq(%w[non oui])
  end

  it "reads every page of a PDF as a form, without leaving images behind" do
    Intake::Scans.allow_pdf!
    dir.join("scans").children.each(&:delete)
    Prawn::Document.generate(dir.join("scans/fiches.pdf").to_s) { 2.times { start_new_page } }
    images = []
    allow(http).to receive(:request) do |request|
      images << Base64.decode64(JSON.parse(request.body).dig("messages", 0, "images", 0))
      instance_double(Net::HTTPResponse, code: "200", body: { message: { content: answer.to_json } }.to_json)
    end

    expect(extract(limit: 2)).to have_attributes(read: 2, remaining: 1)
    expect(extract).to have_attributes(read: 1, remaining: 0)
    expect(sheet.forms.pluck("source_file")).to eq([ "fiches.pdf p.001", "fiches.pdf p.002", "fiches.pdf p.003" ])
    expect(images.map { |image| Vips::Image.new_from_buffer(image, "").height }).to all(be_between(2100, 2339))
    expect(dir.glob("**/*").select(&:file?).map { |path| path.basename.to_s }).to contain_exactly("fiches.pdf", "intake.csv", "intake.lock")
  end

  it "says so when a PDF cannot be opened" do
    dir.join("scans/fiches.pdf").write("not a PDF")

    expect { extract }.to raise_error(ArgumentError, /fiches.pdf cannot be opened/)
  end

  it "goes on where it stopped and keeps the corrections" do
    extract(limit: 1)
    forms = sheet.forms
    forms.first["reviewed"] = "1"
    sheet.write(forms)

    expect(extract).to have_attributes(read: 2, remaining: 0)
    expect(sheet.forms.map(&:reviewed?)).to eq([ true, false, false ])
  end

  it "leaves a failed scan for the next run, without quoting the form in the error" do
    reply(200, '{"first_name": "Alice", ')
    errors = []
    result = described_class.new(scans_dir: dir.join("scans"), sheet:).call { |_position, _total, error| errors << error }

    expect(result).to have_attributes(read: 0, failed: 3, remaining: 3)
    expect(errors.join).not_to include("Alice")
  end

  it "stops at once when Ollama does not answer, or does not have the model" do
    reply(404, "")
    expect { extract }.to raise_error(Intake::OllamaClient::Unavailable, /ollama pull/)

    allow(http).to receive(:start).and_raise(Errno::ECONNREFUSED)
    expect { extract }.to raise_error(Intake::OllamaClient::Unavailable)
  end

  it "reads a sheet saved by Excel in another encoding and with other separators" do
    header = Intake::Form::COLUMNS.join(",")
    dir.join("intake.csv").binwrite("#{header}\na.png,325,Élan\n".encode("Windows-1252"))

    expect(sheet.forms.sole["last_name"]).to eq("Élan")
  end

  it "refuses a sheet that lost a column" do
    dir.join("intake.csv").write("source_file;last_name\na.png;Test\n")

    expect { sheet.forms }.to raise_error(Intake::Sheet::Error, /membership_number/)
  end
end
