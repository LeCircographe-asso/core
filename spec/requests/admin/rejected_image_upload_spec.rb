# frozen_string_literal: true

require "rails_helper"

# An image sent with another invalid field used to crash the page: the unsaved blob has no URL.
RSpec.describe "Admin forms rejected with an image", type: :request do
  before { login_as(create(:user, :admin)) }

  let(:image) { Rack::Test::UploadedFile.new(StringIO.new(Base64.decode64(png)), "image/png", original_filename: "a.png") }
  let(:png) { "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==" }

  it "shows the event form again" do
    post admin_events_path, params: { event: { name: "", date: 1.week.from_now, category: "show", image: image } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "shows the partner form again" do
    post admin_partners_path, params: { partner: { name: "", logo: image } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "shows the board member form again, for a new or an existing member" do
    post admin_board_members_path, params: { board_member: { name: "", role: "x", avatar: image } }
    expect(response).to have_http_status(:unprocessable_content)

    patch admin_board_member_path(create(:board_member)), params: { board_member: { name: "", avatar: image } }
    expect(response).to have_http_status(:unprocessable_content)
  end
end
