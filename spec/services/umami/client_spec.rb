# frozen_string_literal: true

require "rails_helper"

RSpec.describe Umami::Client do
  subject(:client) { described_class.new(api_key: "umami_test", url: "https://analytics.example.org") }

  let(:http) { instance_double(Net::HTTP) }

  before { allow(Net::HTTP).to receive(:start).and_yield(http) }

  def answer(code, body)
    allow(http).to receive(:request).and_return(instance_double(Net::HTTPResponse, code: code.to_s, body: body))
  end

  it "reads JSON with the API key" do
    answer(200, '{"visitors":3}')

    expect(client.get("/api/websites/1/stats", startAt: 10)).to eq("visitors" => 3)
    expect(http).to have_received(:request) do |request|
      expect(request["Authorization"]).to eq("Bearer umami_test")
      expect(request.path).to eq("/api/websites/1/stats?startAt=10")
    end
  end

  it "tells a refused key from an outage" do
    answer(401, "")
    expect { client.get("/x") }.to raise_error(described_class::AccessDenied)

    answer(502, "")
    expect { client.get("/x") }.to raise_error(described_class::Error, /502/)

    answer(200, "<html>")
    expect { client.get("/x") }.to raise_error(described_class::Error)
  end

  it "wraps network failures" do
    [ Errno::ECONNREFUSED, Net::OpenTimeout, SocketError, OpenSSL::SSL::SSLError ].each do |failure|
      allow(Net::HTTP).to receive(:start).and_raise(failure)

      expect { client.get("/x") }.to raise_error(described_class::Error)
    end
  end
end
