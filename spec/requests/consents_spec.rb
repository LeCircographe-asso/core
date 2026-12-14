# frozen_string_literal: true

require "rails_helper"

# Accounts without timestamped consent accept the terms and privacy policy at their next visit (L5).
RSpec.describe "Consent gate", type: :request do
  let(:user) { create(:user, terms_accepted_at: nil, privacy_accepted_at: nil) }

  before { login_as(user) }

  it "sends the member to the consent page before their space" do
    get user_path(user)

    expect(response).to redirect_to(edit_consent_path)
  end

  it "applies to staff in the admin zone too" do
    login_as(create(:user, :volunteer, terms_accepted_at: nil))

    get admin_dashboard_index_path

    expect(response).to redirect_to(edit_consent_path)
  end

  it "keeps the legal pages readable" do
    get page_path("terms")

    expect(response).not_to redirect_to(edit_consent_path)
  end

  it "requires both boxes" do
    patch consent_path, params: { terms: "1" }

    expect(response).to have_http_status(:unprocessable_content)
    expect(user.reload.terms_accepted_at).to be_nil
  end

  it "records both timestamps and returns to the requested page" do
    get user_path(user)

    patch consent_path, params: { terms: "1", privacy: "1" }

    expect(user.reload).to have_attributes(terms_accepted_at: be_present, privacy_accepted_at: be_present)
    expect(response).to redirect_to(user_path(user))
  end

  it "lets an account that already consented through" do
    login_as(create(:user))

    get edit_consent_path

    expect(response).to have_http_status(:redirect)
    expect(response).not_to redirect_to(edit_consent_path)
  end

  context "when a legal text changed after the account accepted it" do
    let(:user) do
      create(:user, terms_accepted_at: LegalTexts.consent_since(:terms) - 1.minute,
                    privacy_accepted_at: LegalTexts.consent_since(:privacy) + 1.minute)
    end

    it "asks again, naming only the changed text and its version" do
      get user_path(user)
      expect(response).to redirect_to(edit_consent_path)

      follow_redirect!
      version = I18n.l(LegalTexts.consent_since(:terms).to_date, format: :long)
      expect(response.body).to include(CGI.escapeHTML(I18n.t("consents.edit.texts.terms", date: version)))
      expect(response.body).not_to include(CGI.escapeHTML(I18n.t("consents.edit.texts.privacy", date: version)))
    end

    it "lets the account through once accepted again" do
      patch consent_path, params: { terms: "1", privacy: "1" }

      get user_path(user)
      expect(response).not_to redirect_to(edit_consent_path)
    end
  end

  it "does not ask again after an edit that keeps the version" do
    login_as(create(:user, terms_accepted_at: LegalTexts.consent_since(:terms) + 1.minute,
                           privacy_accepted_at: LegalTexts.consent_since(:privacy) + 1.minute))

    get edit_consent_path

    expect(response).not_to redirect_to(edit_consent_path)
    expect(response).to have_http_status(:redirect)
  end

  it "shows each text's last update on its page" do
    get page_path("terms")
    expect(response.body).to include("Dernière mise à jour le #{I18n.l(LegalTexts.updated_on(:terms), format: :long, locale: :fr)}")

    get page_path("privacy_policy")
    expect(response.body).to include("Dernière mise à jour le #{I18n.l(LegalTexts.updated_on(:privacy), format: :long, locale: :fr)}")
  end
end
