# frozen_string_literal: true

require "rails_helper"

# Public menu: the phone and the desktop show the same entries, with the same words.
RSpec.describe "Public menu", type: :request do
  # Not memoized: one example visits several pages.
  def page
    Nokogiri::HTML(response.body)
  end

  def links(node)
    node.css("a").map { |link| [ link.text.squish, link["href"] ] }
  end

  def desktop
    page.css("nav ul.flex-row > li").map { |entry| [ entry.at_css("a").text.squish, links(entry).drop(1) ] }
  end

  def phone
    page.css("#accordion-menu > *").map do |entry|
      entry.name == "details" ? [ entry.at_css("summary").text.squish, links(entry) ] : [ entry.text.squish, [] ]
    end
  end

  it "is the same on the phone and on the desktop" do
    get root_path

    expect(desktop.map(&:first)).to eq([ "Le Lieu", "Nos activités", "Adhérer", "À propos", "FAQ" ])
    expect(phone).to eq(desktop)
    expect(desktop.assoc("Nos activités").last).to eq([ [ "Programmation", page_path("news") ], [ "Galerie photos", page_path("gallery") ] ])
  end

  it "highlights the entry that holds the current page" do
    { page_path("gallery") => "Nos activités", page_path("contact_us") => "À propos", page_path("faq") => "FAQ" }.each do |path, label|
      get path

      expect(page.css("nav .nav-active-link").map { |link| link.text.squish }).to eq([ label ])
      expect(page.css("#accordion-menu a[aria-current=page]").pluck("href")).to eq([ path ])
    end
  end
end
