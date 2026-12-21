# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Measure do
  let(:dir) { Pathname(Dir.mktmpdir) }

  after { dir.rmtree }

  it "counts by field where a new reading differs from the forms a person corrected" do
    %w[330 331 332].each { |number| dir.join("#{number}.png").write("image") }
    forms = [ intake_form("330", reviewed: "1"), intake_form("331", reviewed: "1"), intake_form("332"), intake_form("333", reviewed: "1") ]
    extractor = instance_double(Intake::MembershipFormExtractor)
    allow(extractor).to receive(:call).and_return(
      forms[0].data.merge("last_name" => "NOM330", "email" => "faux@example.test", "uncertain_fields" => "email | phone"), forms[1].data.merge("city" => "Albi")
    )
    measure = described_class.new(scans_dir: dir, forms:, extractor:)
    lines = measure.call

    expect(measure.forms.size).to eq(2)
    expect(lines["last_name"]).to have_attributes(right: 2, reported: 0, missed: 0)
    expect(lines["email"]).to have_attributes(right: 1, reported: 1, missed: 0)
    expect(lines["city"]).to have_attributes(right: 1, reported: 0, missed: 1)
    expect(lines["phone"]).to have_attributes(right: 2, needless: 1)
  end
end
