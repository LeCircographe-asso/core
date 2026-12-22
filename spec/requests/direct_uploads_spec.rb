# frozen_string_literal: true

require "rails_helper"

# POST /rails/active_storage/direct_uploads : ouvert à tous par Rails, réservé ici au personnel connecté.
RSpec.describe "Active Storage direct uploads", type: :request do
  let(:blob_params) do
    { blob: { filename: "photo.png", byte_size: 1_024, checksum: "XUFAKrxLKna5cZ2REBfFkg==", content_type: "image/png" } }
  end

  def direct_upload(params = blob_params)
    post rails_direct_uploads_path, params:, as: :json
  end

  it "refuses a visitor who is not signed in" do
    expect { direct_upload }.not_to change(ActiveStorage::Blob, :count)
    expect(response).to have_http_status(:forbidden)
  end

  it "refuses a signed-in member without a staff role" do
    login_as(create(:user, :no_role))

    expect { direct_upload }.not_to change(ActiveStorage::Blob, :count)
    expect(response).to have_http_status(:forbidden)
  end

  it "lets a volunteer upload (rich text editor)" do
    login_as(create(:user, :volunteer))

    expect { direct_upload }.to change(ActiveStorage::Blob, :count).by(1)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("direct_upload", "url")).to be_present
  end

  it "refuses a file over 10 MB" do
    login_as(create(:user, :admin))

    params = blob_params.deep_merge(blob: { byte_size: 10.megabytes + 1 })
    expect { direct_upload(params) }.not_to change(ActiveStorage::Blob, :count)
    expect(response).to have_http_status(:content_too_large)
  end
end
