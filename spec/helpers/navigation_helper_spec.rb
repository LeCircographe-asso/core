# frozen_string_literal: true

require "rails_helper"

RSpec.describe NavigationHelper, type: :helper do
  describe "#nav_link_active?" do
    def visit_path(path)
      allow(helper.request).to receive(:path).and_return(path)
    end

    it "is active on the exact page" do
      visit_path("/about")

      expect(helper.nav_link_active?("/about")).to be(true)
      expect(helper.nav_link_active?("/faq")).to be(false)
    end

    it "covers the pages below only with section: true" do
      visit_path("/about/history")

      expect(helper.nav_link_active?("/about")).to be(false)
      expect(helper.nav_link_active?("/about", section: true)).to be(true)
    end

    it "does not match a page that merely starts with the same letters" do
      visit_path("/aboutus")

      expect(helper.nav_link_active?("/about", section: true)).to be(false)
    end

    it "keeps the home link to the home page, even as a section" do
      visit_path("/faq")

      expect(helper.nav_link_active?("/", section: true)).to be(false)
    end
  end
end
