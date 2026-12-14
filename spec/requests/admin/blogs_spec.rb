# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Blogs", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:blog) { create(:blog, title: "Original") }

  before { login_as(admin) }

  it "updates and deletes a post from the HTML pages" do
    patch admin_blog_path(blog), params: { blog: { title: "Changé" } }
    expect(response).to redirect_to(admin_blogs_path)
    expect(blog.reload.title).to eq("Changé")

    expect { delete admin_blog_path(blog) }.to change(Blog, :count).by(-1)
    expect(response).to redirect_to(admin_blogs_path)
  end

  # The JSON views were scaffold leftovers pointing at a missing partial: they are gone.
  it "serves no JSON" do
    get admin_blogs_path(format: :json)
    expect(response).to have_http_status(:not_acceptable)

    get admin_blog_path(blog, format: :json)
    expect(response).to have_http_status(:not_acceptable)
  end
end
