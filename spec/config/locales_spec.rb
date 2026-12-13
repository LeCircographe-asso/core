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
end
