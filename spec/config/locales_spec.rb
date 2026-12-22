# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Locale files" do
  def texts(locale)
    flatten(YAML.load_file(Rails.root.join("config/locales/#{locale}.yml"), aliases: true).fetch(locale))
  end

  def flatten(hash, prefix = "")
    hash.each_with_object({}) do |(key, value), all|
      value.is_a?(Hash) ? all.merge!(flatten(value, "#{prefix}#{key}.")) : all["#{prefix}#{key}"] = value
    end
  end

  it "have the same keys in French and English" do
    expect(texts("en").keys).to match_array(texts("fr").keys)
  end

  it "use the same variables in French and English" do
    variables = ->(text) { text.to_s.scan(/%\{\w+\}/).uniq.sort }
    english = texts("en")

    expect(texts("fr").reject { |key, text| variables.(text) == variables.(english[key]) }.keys).to be_empty
  end

  # French uses the singular for zero: a « 1 » written in the text would show « 1 séance » for an empty pack.
  it "never shows 1 for a count of zero" do
    french = texts("fr")
    counts = french.select { |key, text| key.end_with?(".one") && text.to_s.match?(/\A1\b/) }.keys

    expect(counts.reject { |key| french.key?(key.sub(/one\z/, "zero")) }).to be_empty
    expect(I18n.t("contribution_badge.sessions", count: 0, locale: :fr)).to eq("0 séance")
  end
end
