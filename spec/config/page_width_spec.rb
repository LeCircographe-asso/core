# frozen_string_literal: true

require "rails_helper"

# Rules written in docs/development/frontend.md ("Largeur des pages et grands écrans").
RSpec.describe "Page widths" do
  it "keeps full-height wrappers out of the admin views" do
    offenders = Rails.root.glob("app/views/admin/**/*.erb").select { |path| path.read.match?(/\b(min-)?h-screen\b/) }

    # .admin-layout already fills the screen and pads the page: one more screen height always scrolls.
    expect(offenders.map { |path| path.relative_path_from(Rails.root).to_s }).to be_empty
  end

  it "sets the width of the page containers in layout.css only" do
    files = Rails.root.glob("app/assets/tailwind/**/*.css").select { |path| path.read.match?(/--page-width[a-z-]*:/) }

    expect(files.map { |path| path.basename.to_s }).to eq([ "layout.css" ])
  end
end
