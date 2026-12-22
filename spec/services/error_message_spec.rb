# frozen_string_literal: true

require "rails_helper"

RSpec.describe ErrorMessage do
  let(:unexpected) { I18n.t("services.errors.unexpected_error") }

  it "keeps the sentence of a business rule" do
    expect(described_class.for(RuntimeError.new("Adhésion Cirque active requise"))).to eq("Adhésion Cirque active requise")
  end

  it "shows the validation errors without any prefix" do
    person = create(:person)
    create(:attendance, person: person)
    error = ActiveRecord::RecordInvalid.new(build(:attendance, person: person).tap(&:valid?))

    expect(described_class.for(error)).to eq("Cette personne est déjà marquée présente ce jour-là")
  end

  it "hides technical details and logs them" do
    allow(Rails.logger).to receive(:error)

    expect(described_class.for(ActiveRecord::RecordNotFound.new("Couldn't find Person with 'id'=9"))).not_to include("Person")
    expect(described_class.for(ActiveRecord::StatementInvalid.new("SQLite3::BusyException"))).to eq(unexpected)
    expect(described_class.for(FrozenError.new("can't modify frozen String"))).to eq(unexpected)
    expect(described_class.for(ActiveRecord::RecordInvalid.new)).to eq(unexpected)
    expect(Rails.logger).to have_received(:error).with(/BusyException/)
  end
end
