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

  describe "public pages" do
    let(:blog) { create(:blog, title: "Nouvelle saison", content: "<p>On rouvre <strong>lundi</strong>.</p>", published_at: Time.zone.local(2026, 3, 14, 10)) }

    def page_html
      Nokogiri::HTML(response.body)
    end

    it "shows the article with its title, date, content and a way back, without its tags" do
      blog.tags << Tag.create!(name: "Trapèze")
      get blog_path(blog)

      article = page_html.at_css("article")
      expect(page_html.css("h1").map { |h1| h1.text.strip }).to eq([ "Nouvelle saison" ])
      expect(article.at_css("time").text).to eq("14 mars 2026")
      expect(article.at_css("strong").text).to eq("lundi")
      expect(article.text).not_to include("Trapèze") # tags are off the screens (2026-12-22)
      expect(article.at_css("img")).to be_nil
      expect(page_html.at_css("a[href='#{page_path('news')}']:contains('#{I18n.t('blogs.show.back')}')")).to be_present
      expect(page_html.at_css("meta[name=description]")["content"]).to eq("On rouvre lundi.")
    end

    it "shows the cover when there is one" do
      blog.cover_image.attach(io: Rails.public_path.join("icon.png").open, filename: "icon.png", content_type: "image/png")
      get blog_path(blog)

      expect(response).to have_http_status(:ok)
      expect(page_html.at_css("article img")["src"]).to include("/rails/active_storage/")
      expect(page_html.at_css("meta[property='og:image']")["content"]).to include("/rails/active_storage/")
    end

    it "lists the real articles, without placeholder text or dead links" do
      blog
      get newsletter_blogs_path
      expect(page_html.css("article h2").map(&:text)).to eq([ "Nouvelle saison" ])
      expect(page_html.at_css("article a")["href"]).to eq(blog_path(blog))

      [ newsletter_blogs_path, blog_path(blog) ].each do |path|
        get path
        expect(response.body).not_to match(/lorem ipsum|unsplash|blog-newsletter|Title:|Content:/i)
        expect(page_html.css("main a[href='#']")).to be_empty
      end
    end

    it "says so when nothing is published" do
      get newsletter_blogs_path
      expect(page_html.text).to include(I18n.t("blogs.grid.empty"))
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
      expect(CGI.unescapeHTML(response.body)).to include(I18n.t("blogs.show.draft"))
    end
  end
end
