# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Security headers", type: :request do
  it "sends Permissions-Policy, which current browsers read instead of Feature-Policy" do
    get page_path("about")

    expect(response.headers["Permissions-Policy"]).to eq("camera=(), microphone=(), geolocation=(), payment=(self), usb=()")
    expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
    expect(response.headers["Content-Security-Policy"]).to include("object-src 'none'")
  end
end
