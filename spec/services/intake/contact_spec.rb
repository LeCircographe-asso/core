# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Contact do
  it "leaves out the dots of the lines printed to write on, not those of the words" do
    expect([ "Jonglerie.........", "..J.o.n.g.l.e.r.i.e..", ". . . Jonglerie . . .", "Jonglerie…" ].map { |text| described_class.text(text) }).to all(eq("Jonglerie"))
    expect([ "Étudiant.e", "J.P. Martin", "12 av. Jean", "....", nil ].map { |text| described_class.text(text) }).to eq([ "Étudiant.e", "J.P. Martin", "12 av. Jean", nil, nil ])
    expect(described_class.email("....lea.test@example.test.....")).to eq("lea.test@example.test")
  end

  it "writes dates one way, and leaves alone what is not one" do
    expect([ "..29/07/1980..", "29 - 7 - 80", "29.07.1980" ].map { |text| described_class.date(text) }).to all(eq("29/07/1980"))
    expect([ "1980-07-29", "31/02/1980", "juillet" ].map { |text| described_class.date(text) }).to eq([ "1980-07-29", "31/02/1980", "juillet" ])
  end

  it "writes phones in pairs, without dots, and leaves the others alone" do
    expect([ "06.12.00.45.78", "0612004578", "+33 6 12 00 45 78", "0033612004578", "+33 (0)6 12 00 45 78" ].map { |text| described_class.phone(text) })
      .to all(eq("06 12 00 45 78"))
    expect([ "+32 470 00 03 30", "612004578", nil ].map { |text| described_class.phone(text) }).to eq([ "+32 470 00 03 30", "612004578", nil ])
  end

  it "removes from an email what no email can hold" do
    expect([ "LÉA.TEST@.EXAMPLE.TEST", "lea.test @example,test", "lea..test@example.test." ].map { |text| described_class.email(text) })
      .to all(eq("lea.test@example.test"))
    expect(described_class.email("illisible")).to eq("illisible")
  end

  it "proposes the right provider for a mistyped one only" do
    expect(%w[a@gmial.com a@gmail.fr a@hotmial.fr a@laposte.fr].map { |text| described_class.email_suggestion(text) })
      .to eq(%w[a@gmail.com a@gmail.com a@hotmail.fr a@laposte.net])
    expect(%w[a@yahoo.fr a@asso-exemple.org a@example.test illisible].map { |text| described_class.email_suggestion(text) }).to all(be_nil)
    expect(described_class.email_suggestion("a@gmai.org", known: %w[gmai.org])).to be_nil
  end
end
