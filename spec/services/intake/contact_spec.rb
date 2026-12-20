# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Contact do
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
