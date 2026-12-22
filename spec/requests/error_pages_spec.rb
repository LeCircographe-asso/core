# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Error pages", type: :request do
  describe "routing 404 (catch-all)" do
    # The app renders this page itself: its nonce-based CSP refuses an inline <style>.
    it "takes its styles from a file, not from an inline tag" do
      get "/this-route-does-not-exist-xyz"

      expect(response.body).to include('href="/404.css"')
      expect(response.body).not_to include("<style")
      expect(Rails.public_path.join("404.css")).to exist
    end

    it "carries the noindex header" do
      get "/this-route-does-not-exist-xyz"

      expect(response.headers["X-Robots-Tag"]).to eq("noindex, nofollow")
    end
  end

  describe "ActiveRecord::RecordNotFound (e.g. Model.find on a bad id)" do
    # In staging/production, Rails renders this via ActionDispatch::PublicExceptions —
    # a fresh response built outside the controller, so ApplicationController#set_robots_header
    # never runs; only a noindex meta tag baked into public/404.html itself protects this path.
    # Can't assert this end-to-end through a request here: config.consider_all_requests_local
    # is true in test (config/environments/test.rb), so Rails renders its own verbose debug
    # page instead of public/404.html for any unhandled exception — checking the static file's
    # content directly is the only way to cover what actually ships.
    it "still returns a 404 status" do
      get "/events/999999"

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "an outdated browser" do
    it "gets its page in French, styled from a file" do
      get root_path, headers: { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/90.0.4430.93 Safari/537.36" }

      expect(response).to have_http_status(:not_acceptable)
      expect(response.body).to include("Ton navigateur est trop ancien", 'href="/500.css"')
    end
  end

  it "has a title of its own for each error" do
    titles = Rails.public_path.glob("{4,5}*.html").map { |file| Nokogiri::HTML(file.read).at_css("h1").text }

    expect(titles.size).to eq(5)
    expect(titles.uniq).to eq(titles)
  end

  describe "static error pages (served directly by ActionDispatch::PublicExceptions)" do
    %w[400 404 406-unsupported-browser 422 500].each do |name|
      it "#{name}: in French, not indexed, styled from a file, with links that lead somewhere" do
        html = Rails.public_path.join("#{name}.html").read
        page = Nokogiri::HTML(html)

        expect(page.at_css("html")["lang"]).to eq("fr")
        expect(html).to include('<meta name="robots" content="noindex, nofollow" />')
        expect(page.css("style, [style]")).to be_empty
        expect(Rails.public_path.join(page.at_css("link[rel=stylesheet]")["href"].delete_prefix("/"))).to exist
        page.css("a").pluck("href").each do |path|
          get path
          expect(response).to have_http_status(:ok), "#{path} -> #{response.status}"
        end
      end
    end
  end
end
