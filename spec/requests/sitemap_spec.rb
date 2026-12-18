# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sitemap" do
  let(:sitemap) { Nokogiri::XML(Rails.public_path.join("sitemap.xml").read) }
  let(:urls) { sitemap.xpath("//xmlns:url/xmlns:loc").map(&:text) }

  it "lists only the home page, the only page Google may index" do
    expect(Rails.application.config.x.seo_indexable_actions).to eq(%w[home#index])
    expect(urls).to eq([ "https://lecircographe.fr/" ])
  end

  it "is valid sitemap XML" do
    expect(sitemap.errors).to be_empty
    expect(sitemap.root.namespace.href).to eq("http://www.sitemaps.org/schemas/sitemap/0.9")
  end

  it "is announced in robots.txt" do
    expect(Rails.public_path.join("robots.txt").read).to include("Sitemap: https://lecircographe.fr/sitemap.xml")
  end
end
