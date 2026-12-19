# frozen_string_literal: true

require "rails_helper"

RSpec.describe FilePickerHelper do
  it "shows the button and the empty state in the page's language, around the real field" do
    html = Capybara.string(helper.file_picker(helper.file_field_tag(:logo)))

    expect(html).to have_css(".file-picker input[type=file][name=logo]", visible: :all)
    expect(html).to have_text("Choisir un fichier").and have_text("Aucun fichier choisi")
  end

  it "is used by every file field" do
    bare = Rails.root.glob("app/views/**/*.erb").select { |view| view.read.match?(/(?<!file_picker )\b\w+\.file_field\b/) }

    expect(bare).to be_empty
  end
end
