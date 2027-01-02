# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sitemap", type: :request do
  def sitemap_urls
    get sitemap_path
    Nokogiri::XML(response.body).xpath("//xmlns:url/xmlns:loc").map { URI(it.text).path }
  end

  before do
    allow(FeatureFlag).to receive(:enabled?).and_call_original
    allow(FeatureFlag).to receive(:enabled?).with(:blog).and_return(true)
  end

  it "serves valid sitemap XML without signing in" do
    get sitemap_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/xml")
    expect(Nokogiri::XML(response.body).root.namespace.href).to eq("http://www.sitemaps.org/schemas/sitemap/0.9")
  end

  it "only lists pages Google may index, and carries no noindex itself" do
    Rails.application.config.x.seo_indexable = true
    create(:event, status: :published)
    GalleryAlbum.create!(title: "Gala 2026", status: :published)
    create(:blog)

    urls = sitemap_urls
    expect(response.headers["X-Robots-Tag"]).to be_nil

    urls.each do |path|
      get path
      expect(response).to have_http_status(:ok), path
      expect(response.headers["X-Robots-Tag"]).to be_nil, path
    end
  ensure
    Rails.application.config.x.seo_indexable = false
  end

  it "lists the home page and the content pages, not the legal or account pages" do
    urls = sitemap_urls

    expect(urls).to include("/", "/association", "/adhesion", "/actualites", "/galerie", "/faq", "/contact", "/about")
    expect(urls).not_to include("/mentions-legales", "/confidentialite", "/newsletter/desinscription-confirmee")
    expect(urls.grep(%r{\A/(admin|session|passwords)})).to be_empty
  end

  it "lists published events, albums and articles only" do
    event = create(:event, status: :published)
    draft_event = create(:event, status: :draft)
    album = GalleryAlbum.create!(title: "Gala 2026", status: :published)
    GalleryAlbum.create!(title: "Brouillon", status: :draft)
    blog = create(:blog)
    draft_blog = create(:blog, :draft)

    urls = sitemap_urls

    expect(urls).to include(event_path(event), gallery_album_path(album), blog_path(blog))
    expect(urls).not_to include(event_path(draft_event), "/galerie/brouillon", blog_path(draft_blog))
  end

  it "leaves articles out while the blog is switched off" do
    allow(FeatureFlag).to receive(:enabled?).with(:blog).and_return(false)
    blog = create(:blog)

    expect(sitemap_urls).not_to include(blog_path(blog))
  end

  it "is announced in robots.txt" do
    expect(Rails.public_path.join("robots.txt").read).to include("Sitemap: https://lecircographe.fr/sitemap.xml")
  end
end
