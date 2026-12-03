# frozen_string_literal: true

require "rails_helper"

# Puma loads config/puma/<environment>.rb INSTEAD of config/puma.rb when it exists. Such files once hid the
# solid_queue and litestream plugins: no background job ran, no email left, the database was not replicated.
RSpec.describe "Puma configuration" do
  it "has no per-environment file hiding config/puma.rb" do
    expect(Rails.root.glob("config/puma/*.rb")).to be_empty
  end

  it "starts Solid Queue and Litestream from config/puma.rb when the deploy asks for it" do
    config = Rails.root.join("config/puma.rb").read

    expect(config).to match(/^plugin :solid_queue if ENV\["SOLID_QUEUE_IN_PUMA"\]/)
    expect(config).to match(/^plugin :litestream if ENV\["LITESTREAM_REPLICATE_IN_PUMA"\]/)
  end
end
