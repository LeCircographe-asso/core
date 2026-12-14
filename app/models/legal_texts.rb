# frozen_string_literal: true

# Dates of the legal texts (app/views/pages/terms*.html.erb, privacy_policy*.html.erb).
#
# - updated_on: « Dernière mise à jour le … » on the page. Move it with any edit of the text.
# - consent_since: an account that accepted before this date accepts again at its next page
#   (User#consent_required?, ConsentsController). Move it only for a change people must agree
#   to, not for a typo, the address or the SIRET.
module LegalTexts
  Text = Data.define(:updated_on, :consent_since)

  TEXTS = {
    terms: Text.new(updated_on: Date.new(2026, 12, 14), consent_since: Date.new(2025, 3, 18)),
    privacy: Text.new(updated_on: Date.new(2026, 12, 14), consent_since: Date.new(2025, 3, 18))
  }.freeze

  module_function

  def updated_on(text) = TEXTS.fetch(text).updated_on

  # Start of that day in the app's time zone: an acceptance earlier than this is out of date.
  def consent_since(text) = TEXTS.fetch(text).consent_since.in_time_zone
end
