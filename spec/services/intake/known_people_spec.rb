# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::KnownPeople do
  let(:dir) { Pathname(Dir.mktmpdir) }

  before do
    dir.join("adherents_2025.csv").write(import_csv(
      import_csv_line(first_name: "Élodie", last_name: "Martin", birth_date: "29/07/1980", email: "elodie.martin@example.test", phone: "0611000001"),
      import_csv_line(member_number: "25C002", first_name: "Hugo", last_name: "Durand", birth_date: "01/02/1990", email: "hugo@example.test", phone: "0611000002")
    ))
  end

  after { dir.rmtree }

  def corrections(**fields) = described_class.new(dir).corrections(intake_form(**fields))

  it "gives what a misread form of a known member should say" do
    expect(corrections(first_name: "Elodie", last_name: "Martim", birth_date: "29/07/1986", email: "elodie.martin@example.test", phone: nil))
      .to eq("last_name" => "Martin", "birth_date" => "29/07/1980", "phone" => "06 11 00 00 01")
  end

  it "keeps a new phone or email: only small differences are misreadings" do
    expect(corrections(first_name: "Hugo", last_name: "Durand", birth_date: "01/02/1990", email: "autre.adresse@example.test", phone: "0799887766")).to eq({})
  end

  it "does not take a namesake for a known member" do
    expect(corrections(first_name: "Hugo", last_name: "Durand", birth_date: "14/11/2003", email: "hd@example.test", phone: "0799887766")).to eq({})
    expect(corrections(first_name: "Zoé", last_name: "Durand", birth_date: "01/02/1990", email: "hugo@example.test")).to eq({})
  end

  it "knows nobody without a file" do
    expect(described_class.new(dir.join("empty")).corrections(intake_form)).to eq({})
  end
end
