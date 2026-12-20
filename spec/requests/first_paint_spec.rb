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

  it "preloads the font of the home title, so the title does not jump" do
    get root_path

    preload = Nokogiri::HTML5(response.body).at_css("link[rel=preload][as=font]")
    font = Rails.application.assets.load_path.find("tailwind.css").compiled_content[%r{/assets/fonts/Circographe-Regular-\h+\.woff}]
    expect(preload["href"]).to eq(font)
    expect(preload["crossorigin"]).to eq("anonymous")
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
