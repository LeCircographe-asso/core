# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Readable public addresses", type: :request do
  before do
    allow(FeatureFlag).to receive(:enabled?).and_call_original
    allow(FeatureFlag).to receive(:enabled?).with(:blog).and_return(true)
  end

  it "shows an event at its readable address and redirects the old numbered one" do
    event = create(:event, name: "Gala 2026", status: :published)

    get "/events/gala-2026"
    expect(response).to have_http_status(:ok)

    get "/events/#{event.id}"
    expect(response).to redirect_to("/events/gala-2026")
    expect(response).to have_http_status(:moved_permanently)
  end

  it "shows an article at its readable address and redirects the old numbered one" do
    blog = create(:blog, title: "Portes ouvertes")

    get "/blogs/portes-ouvertes"
    expect(response).to have_http_status(:ok)

    get "/blogs/#{blog.id}"
    expect(response).to redirect_to("/blogs/portes-ouvertes")
    expect(response).to have_http_status(:moved_permanently)
  end

  it "keeps the member's account without any number in its address" do
    user = create(:user)
    login_as(user)

    get "/mon-compte"
    expect(response).to have_http_status(:ok)

    get "/users/#{user.id}"
    expect(response).to redirect_to("/mon-compte")
    expect(response).to have_http_status(:moved_permanently)
  end
end
