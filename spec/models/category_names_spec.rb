# frozen_string_literal: true

require "rails_helper"

# Event categories are named by the translations; memberships by the catalogue, where an admin renames them.
RSpec.describe "Category names" do
  it "reads event categories from the translations, in French and in English" do
    expect(Event.new(category: :workshop).category_humanized).to eq(I18n.t("events.categories.workshop"))
    %i[fr en].each do |locale|
      Event.categories.each_key { |key| expect(I18n.exists?("events.categories.#{key}", locale)).to be(true), "#{locale}: #{key}" }
    end
  end

  it "reads membership names from the catalogue" do
    price = create(:membership_type, category: :circus)
    price.membership_category.update!(name: "Pratique")

    expect([ MembershipType.category_name(:circus), price.reload.category_humanized, MembershipCategory.training_names ]).to all(eq("Pratique"))
  end
end
