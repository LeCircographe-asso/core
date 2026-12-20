# frozen_string_literal: true

require "rails_helper"

# What a phone needs to show a page quickly. Rules: docs/development/frontend.md.
RSpec.describe "First paint", type: :request do
  it "shows the home hero without waiting for JavaScript" do
    get root_path

    hero = Nokogiri::HTML5(response.body).at_css("[data-home-animations-scope] > section")
    expect(hero.at_css("h1").text.squish).to eq("Le Circographe")
    expect(hero.css("[class~='opacity-0']")).to be_empty
  end

  it "reveals the home title in CSS, and leaves it alone for people who prefer less motion" do
    css = Rails.root.join("app/assets/tailwind/components/layout.css").read
    script = Rails.root.join("app/javascript/home_animations.js").read

    expect(css[/@media \(prefers-reduced-motion: no-preference\) \{.*/m]).to include("animation: home-title-reveal")
    expect(css.split("@media (prefers-reduced-motion: no-preference)").first).not_to include("home-title-reveal")
    expect(script).not_to match(/opacity:/)
  end

  it "preloads the font of the home title, so the title does not jump" do
    get root_path

    preload = Nokogiri::HTML5(response.body).at_css("link[rel=preload][as=font]")
    font = Rails.application.assets.load_path.find("tailwind.css").compiled_content[%r{/assets/fonts/Circographe-Regular-\h+\.woff}]
    expect(preload["href"]).to eq(font)
    expect(preload["crossorigin"]).to eq("anonymous")
  end

  it "keeps the place of every image while it loads" do
    get root_path

    images = Nokogiri::HTML5(response.body).css("img")
    expect(images.reject { |image| image["width"] && image["height"] }.pluck("src")).to be_empty
  end

  it "offers the small logo to the screens that need no more" do
    get root_path

    logos = Nokogiri::HTML5(response.body).css("img[src*='/logo-']")
    expect(logos.pluck("srcset")).to all(match(%r{\A/assets/small/logo-\h+\.webp 320w, /assets/logo-\h+\.webp 647w\z}))
    expect(logos.size).to eq(2)
  end

  # Every visitor downloads it: tab icon, install banner, app icon.
  it "keeps the site icon light" do
    expect(Rails.public_path.join("icon.png").size).to be < 30.kilobytes
  end

  it "loads no stylesheet from another server" do
    get root_path

    stylesheets = Nokogiri::HTML5(response.body).css("link[rel=stylesheet]").pluck("href")
    expect(stylesheets).to include(a_string_matching(%r{\A/assets/font-awesome-\h+\.css\z}))
    expect(stylesheets).to all(start_with("/assets/"))
  end

  it "serves the Font Awesome fonts from the site" do
    css = Rails.application.assets.load_path.find("font-awesome.css").compiled_content
    fonts = css.scan(/url\(([^)]*)\)/).flatten

    expect(fonts.size).to eq(3)
    expect(fonts).to all(match(%r{\A"/assets/fonts/fa-[a-z]+-\d+-\h+\.woff2"\z}))
  end

  it "knows every Font Awesome icon named in the views" do
    css = Rails.root.join("vendor/assets/stylesheets/font-awesome.css").read
    used = Rails.root.glob("app/{views,helpers,components,javascript}/**/*.{erb,rb,js}")
                .flat_map { |path| path.read.scan(/\bfa[srb]? fa-([a-z][a-z0-9-]*[a-z0-9])/) }.flatten.uniq

    expect(used).not_to be_empty
    expect(used.reject { |icon| css.match?(/\.fa-#{icon}:before/) }).to be_empty
  end
end
