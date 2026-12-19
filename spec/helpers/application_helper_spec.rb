# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#euros" do
    it "drops cents on round amounts and keeps two digits otherwise" do
      expect(helper.euros(100)).to eq("1 €")
      expect(helper.euros(750)).to eq("7,50 €")
      expect(helper.euros(123_456)).to eq("1 234,56 €")
    end

    it "shows or rounds the cents on request" do
      expect(helper.euros(100, decimals: true)).to eq("1,00 €")
      expect(helper.euros(nil, decimals: true)).to eq("0,00 €")
      expect(helper.euros(123_456, decimals: false)).to eq("1 235 €")
    end

    it "writes the same amount in English" do
      I18n.with_locale(:en) { expect(helper.euros(123_456)).to eq("1 234,56 €") }
    end
  end

  describe "French pluralize" do
    it "pluralizes French words in views" do
      I18n.with_locale(:fr) do
        expect(helper.pluralize(2, "cotisation")).to eq("2 cotisations")
        expect(helper.pluralize(1, "séance")).to eq("1 séance")
        expect(helper.pluralize(3, "prix")).to eq("3 prix")
      end
    end
  end

  describe "#responsive_image_tag" do
    it "offers the small copy of a hero photo" do
      html = helper.responsive_image_tag("hero_01.webp", sizes: "50vw", alt: "")

      expect(html).to match(/srcset="[^"]*small\/hero_01[^"]* 800w,[^"]*hero_01[^"]* 1800w"/)
      expect(html).to include('sizes="50vw"')
    end

    it "leaves other images unchanged" do
      expect(helper.responsive_image_tag("logo.webp", alt: "")).not_to include("srcset")
    end
  end

  describe "#news_carousel_image_sources" do
    it "returns sorted unique filenames capped by limit" do
      allow(helper).to receive(:hero_image_pool).and_return(%w[hero_03.webp hero_01.webp hero_02.webp hero_01.webp])
      expect(helper.news_carousel_image_sources(limit: 2)).to eq(%w[hero_01.webp hero_02.webp])
    end

    it "uses limit 1 when limit is below 1" do
      allow(helper).to receive(:hero_image_pool).and_return(%w[b.webp a.webp])
      expect(helper.news_carousel_image_sources(limit: -5)).to eq(%w[a.webp])
    end

    it "caps at 24 slides" do
      pool = (1..30).map { |i| format("hero_%02d.webp", i) }
      allow(helper).to receive(:hero_image_pool).and_return(pool)
      expect(helper.news_carousel_image_sources(limit: 100).size).to eq(24)
    end
  end

  describe "#payment_method_options" do
    it "excludes 'offered' when there is no current_user" do
      allow(helper).to receive(:current_user).and_return(nil)
      expect(helper.payment_method_options.map(&:last)).not_to include("offered")
    end

    it "excludes 'offered' for a volunteer" do
      allow(helper).to receive(:current_user).and_return(create(:user, :volunteer))
      expect(helper.payment_method_options.map(&:last)).not_to include("offered")
    end

    it "includes 'offered' for an admin" do
      allow(helper).to receive(:current_user).and_return(create(:user, :admin))
      expect(helper.payment_method_options.map(&:last)).to include("offered")
    end
  end
end
