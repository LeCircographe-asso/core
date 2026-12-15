# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::ImportRunsHelper, type: :helper do
  it "spells durations and time left in plain words" do
    expect(helper.import_duration(12)).to eq("12 secondes")
    expect(helper.import_duration(190)).to eq("3 min 10 s")
    expect(helper.import_time_left(45)).to eq("moins d'une minute restante")
    expect(helper.import_time_left(130)).to eq("environ 3 minutes restantes")
  end
end
