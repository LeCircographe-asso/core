# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Unmatched routes", type: :request do
  it "serves the branded 404 page for an unknown path" do
    get "/this-route-does-not-exist-xyz"

    expect(response).to have_http_status(:not_found)
  end

  it "enqueues an automatic bug report job" do
    expect do
      get "/this-route-does-not-exist-xyz"
    end.to have_enqueued_job(Support::AutomaticBugReportJob)
  end

  # In test, Propshaft's own server answers /assets/ before the catch-all route; with precompiled
  # assets (staging, production) the request reaches it. So the action is called directly.
  describe "missing assets" do
    def request_missing(path)
      ApplicationController.action(:url_not_found).call(Rack::MockRequest.env_for(path)).first
    end

    it "does not report a fingerprinted asset of a former deploy" do
      expect { expect(request_missing("/assets/tailwind-880d5d6c.css")).to eq(404) }
        .not_to have_enqueued_job(Support::AutomaticBugReportJob)
    end

    it "still reports a missing asset without a fingerprint" do
      expect { expect(request_missing("/assets/missing-picture.png")).to eq(404) }
        .to have_enqueued_job(Support::AutomaticBugReportJob)
    end
  end

  it "has a favicon.ico, which browsers ask for on their own" do
    expect(Rails.public_path.join("favicon.ico").binread(4)).to eq("\x00\x00\x01\x00".b)
  end

  it "keeps catching unknown paths outside /rails/" do
    get "/rails-like/active_storage/nothing"

    expect(response).to have_http_status(:not_found)
  end

  it "does not require authentication" do
    get "/this-route-does-not-exist-xyz"

    expect(response).not_to redirect_to(new_session_path)
  end

  # The engine routes are drawn after the app routes: the catch-all must not shadow them.
  describe "Active Storage URLs" do
    let(:blob) do
      ActiveStorage::Blob.create_and_upload!(io: Rails.root.join("app/assets/images/lelieu1.webp").open, filename: "lelieu1.webp")
    end

    it "serves blob redirects instead of the 404 page" do
      expect { get rails_blob_path(blob) }.not_to have_enqueued_job(Support::AutomaticBugReportJob)

      expect(response).to have_http_status(:found)
    end

    it "serves variant redirects instead of the 404 page" do
      expect { get rails_representation_path(blob.variant(resize_to_limit: [ 100, 100 ])) }.not_to have_enqueued_job(Support::AutomaticBugReportJob)

      expect(response).to have_http_status(:found)
    end
  end
end
