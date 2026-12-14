# frozen_string_literal: true

require "rails_helper"

RSpec.describe Notepad do
  describe ".current" do
    it "takes over the note still kept in the cache the first time, then keeps a single row" do
      allow(Rails.cache).to receive(:read).with(Notepad::LEGACY_CACHE_KEY).and_return("Clés au bureau")

      expect(described_class.current.body).to eq("Clés au bureau")
      expect(described_class.current).to eq(described_class.first)
      expect(described_class.count).to eq(1)
    end

    it "reads the row another request has just created instead of adding a second one" do
      allow(described_class).to receive(:find_by).and_return(nil)
      described_class.create!(id: Notepad::SINGLETON_ID, body: "Créée en parallèle")

      expect(described_class.current.body).to eq("Créée en parallèle")
      expect(described_class.count).to eq(1)
    end

    it "starts empty when there is nothing in the cache" do
      allow(Rails.cache).to receive(:read).with(Notepad::LEGACY_CACHE_KEY).and_return(nil)

      expect(described_class.current.body).to eq("")
    end
  end
end
