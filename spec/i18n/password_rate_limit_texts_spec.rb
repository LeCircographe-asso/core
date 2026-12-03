# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Password rate limit messages" do
  %w[passwords.rate_limited_alert passwords.reset_rate_limited_alert].each do |key|
    it "has #{key} in French and English" do
      expect(I18n.t(key, locale: :fr, raise: true)).to start_with("Trop")
      expect(I18n.t(key, locale: :en, raise: true)).to start_with("Too many")
    end
  end
end
