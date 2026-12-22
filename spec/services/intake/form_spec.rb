# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Form do
  def number(written) = described_class.new("membership_number" => written)["membership_number"]

  it "gives the member number its only form, however it was read" do
    expect([ "26C358", "26 C 358", "26 < 358", "26(358", "260358", "26358", "358", "26c35B", "2GC358", "26 C3 58" ].map { |written| number(written) }).to all(eq("26C358"))
    expect([ "26U012", "25C010", "26C3", "???" ].map { |written| number(written) }).to eq([ "26U012", "25C010", "26C3", "???" ])
  end

  it "keeps the scanned page of another person written on the same sheet, but not its place" do
    first, second = [ "scan 325 à 374.pdf p.003", "scan 325 à 374.pdf p.003 #2" ].map { |name| described_class.new("source_file" => name) }

    expect(second).to have_attributes(page_name: "scan 325 à 374.pdf p.003", extra?: true, numbers_in_file: 325..374, number_by_place: nil)
    expect(first).to have_attributes(extra?: false, number_by_place: "26C327")
  end
end
