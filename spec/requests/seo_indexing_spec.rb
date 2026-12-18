# frozen_string_literal: true

require "rails_helper"

RSpec.describe "SEO indexing", type: :request do
  describe "X-Robots-Tag header" do
    it "blocks indexing on every response while seo_indexable is disabled" do
      Rails.application.config.x.seo_indexable = false

      get new_session_path

      expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow")
    end

    it "keeps blocking non-whitelisted pages even once seo_indexable is enabled" do
      Rails.application.config.x.seo_indexable = true

      get new_session_path

      expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow")
    ensure
      Rails.application.config.x.seo_indexable = false
    end

    it "lets content pages be indexed and keeps legal pages out once seo_indexable is enabled" do
      Rails.application.config.x.seo_indexable = true

      %w[/association /adhesion /faq].each do |path|
        get path
        expect(response.headers["X-Robots-Tag"]).to be_nil, path
      end
      %w[/mentions-legales /confidentialite].each do |path|
        get path
        expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow"), path
      end
    ensure
      Rails.application.config.x.seo_indexable = false
    end

    it "lets a published event be indexed once seo_indexable is enabled" do
      Rails.application.config.x.seo_indexable = true

      get event_path(create(:event, status: :published))

      expect(response.headers["X-Robots-Tag"]).to be_nil
    ensure
      Rails.application.config.x.seo_indexable = false
    end

    it "omits the header on the home page once seo_indexable is enabled" do
      Rails.application.config.x.seo_indexable = true

      get root_path

      expect(response.headers["X-Robots-Tag"]).to be_nil
    ensure
      Rails.application.config.x.seo_indexable = false
    end
  end
end
