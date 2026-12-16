# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Blogs", type: :request do
  describe "GET /blogs (index)" do
    it "is accessible without authentication" do
      get newsletter_blogs_path

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /blogs/:id (show)" do
    let(:blog) { create(:blog) }

    it "is accessible without authentication" do
      get blog_path(blog)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /blogs/latest" do
    it "is accessible without authentication" do
      get latest_blogs_path

      expect(response).to have_http_status(:ok)
    end
  end

  describe "drafts" do
    let!(:draft) { create(:blog, :draft, title: "Article secret") }

    it "never shows them to the public" do
      create(:blog, title: "Article visible")

      [ newsletter_blogs_path, latest_blogs_path, page_path("news") ].each do |path|
        get path
        expect(response.body).to include("Article visible")
        expect(response.body).not_to include("Article secret")
      end
      get blog_path(draft)
      expect(response).to have_http_status(:not_found)
    end

    it "hides them from members but lets the team preview them" do
      login_as(create(:user))
      get blog_path(draft)
      expect(response).to have_http_status(:not_found)

      login_as(create(:user, :admin))
      get blog_path(draft)
      expect(response).to have_http_status(:ok)
    end
  end
end
