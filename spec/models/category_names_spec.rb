# frozen_string_literal: true

require "rails_helper"

# Category names live in the translations, so another association can rename them in one place.
RSpec.describe Categorizable do
  it "reads membership category names from the translations" do
    expect(MembershipType.category_name(:circus)).to eq(I18n.t("membership_types.categories.circus"))
    expect(MembershipType.new(category: :basic).category_humanized).to eq(I18n.t("membership_types.categories.basic"))
    expect(Event.new(category: :workshop).category_humanized).to eq(I18n.t("events.categories.workshop"))
  end

  it "has a name for every stored category, in French and in English" do
    %i[fr en].each do |locale|
      I18n.with_locale(locale) do
        MembershipType.categories.each_key do |key|
          expect(I18n.exists?("membership_types.categories.#{key}")).to be(true), "#{locale}: #{key}"
          expect(I18n.exists?("membership_types.hints.#{key}")).to be(true), "#{locale}: hint #{key}"
        end
        Event.categories.each_key { |key| expect(I18n.exists?("events.categories.#{key}")).to be(true), "#{locale}: #{key}" }
      end
    end
  end

  it "follows a renamed category in admin messages" do
    allow(MembershipType).to receive(:category_name).and_call_original
    allow(MembershipType).to receive(:category_name).with(:circus).and_return("Pratique")

    expect(I18n.t("membership_types.circus_required", category: MembershipType.category_name(:circus)))
      .to eq("Adhésion Pratique active requise")
  end
end
