# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::AddressBook do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:http) { instance_double(Net::HTTP) }
  let(:book) { described_class.new(dir.join("addresses.json")) }

  before { allow(Net::HTTP).to receive(:start).and_yield(http) }
  after { dir.rmtree }

  def answer(name, score: 0.8, postcode: "31000")
    body = { features: [ { properties: { name:, postcode:, city: "Toulouse", score: } } ] }.to_json
    allow(http).to receive(:get).and_return(instance_double(Net::HTTPResponse, code: "200", body:))
  end

  def form(address, **fields) = intake_form(address:, **fields).tap { |form| book.prepare([ form ]) }

  it "sends the address, postal code and town, and nothing about the person" do
    answer("14 Rue de Metz")
    form("14 rue de Metz")

    expect(http).to have_received(:get).with("/search/?q=14+rue+de+Metz+31000+Toulouse&limit=1")
  end

  it "takes the official writing of the same address, then asks nothing more" do
    answer("12bis Avenue Jean Jaurès")
    read = form("12 BIS av. jean jaures", city: "TOULOUSE")
    book.tidy(read)
    described_class.new(dir.join("addresses.json")).prepare([ read, form("12 BIS av. jean jaures", city: "TOULOUSE") ])

    expect(read.data).to include("address" => "12 bis avenue Jean Jaurès", "city" => "Toulouse")
    expect(book.suggestion(read)).to be_nil
    expect(http).to have_received(:get).at_most(:twice)
  end

  it "only proposes an address that is close, or in another postal code" do
    answer("3 Chemin de la Save")
    near = form("3 chemin de la Gare")
    answer("14 Rue de Metz")
    elsewhere = form("14 rue de Metz", postal_code: "39000")
    [ near, elsewhere ].each { |read| book.tidy(read) }

    expect([ near, elsewhere ].pluck("address")).to eq([ "3 chemin de la Gare", "14 rue de Metz" ])
    expect(book.suggestion(near).to_s).to eq("3 chemin de la Save, 31000 Toulouse")
    expect(book.suggestion(elsewhere).to_s).to eq("14 rue de Metz, 31000 Toulouse")
  end

  it "says when nothing looks like it, and stays quiet without a network or outside France" do
    answer("Rue de Metz", score: 0.51)
    expect(book.unknown?(form("chez Mamie"))).to be(true)

    allow(Net::HTTP).to receive(:start).and_raise(SocketError)
    expect(book.unknown?(form("1 rue Coupée"))).to be(false)
    expect(book.error).to include("SocketError")
    expect(book.unknown?(form("1 rue de Liège", postal_code: "1000"))).to be(false)
  end
end
