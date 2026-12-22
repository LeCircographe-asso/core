# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Account activation (first login)", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:person) { create(:person, first_name: "Léa", email: "lea@example.com") }
  let(:token) { person.generate_token_for(:account_activation) }
  let(:valid_params) { { password: "un-mot-de-passe", password_confirmation: "un-mot-de-passe", terms: "1", privacy: "1" } }

  describe "GET /account_activations/new" do
    it "points people who are not members yet to sign-up" do
      allow(FeatureFlag).to receive(:enabled?).and_call_original
      allow(FeatureFlag).to receive(:enabled?).with(:public_registration).and_return(true)
      get new_account_activation_path
      expect(response.body).to include(I18n.t("account_activations.new.not_a_member"))
    end

    it "does not offer sign-up while it is closed" do
      allow(FeatureFlag).to receive(:enabled?).and_call_original
      allow(FeatureFlag).to receive(:enabled?).with(:public_registration).and_return(false)
      get new_account_activation_path
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include(I18n.t("account_activations.new.not_a_member"))
    end
  end

  describe "POST /account_activations (request the link)" do
    it "emails the link to a member record without an account" do
      person

      expect do
        post account_activations_path, params: { email_address: " Lea@Example.com " }
      end.to have_enqueued_mail(AccountActivationMailer, :invite).with(person)

      expect(response).to redirect_to(new_session_path)
    end

    it "tells a closed account so by email, with the same answer" do
      user = create(:user)
      user.archive!

      expect { post account_activations_path, params: { email_address: user.email_address } }
        .to have_enqueued_mail(PasswordsMailer, :account_closed).with(user)
      expect(flash[:info]).to eq(I18n.t("account_activations.create.sent_generic"))
    end

    it "answers the same and sends nothing when the email is unknown" do
      expect { post account_activations_path, params: { email_address: "missing@example.com" } }
        .not_to have_enqueued_mail
      expect(flash[:info]).to eq(I18n.t("account_activations.create.sent_generic"))
    end

    # Same rule as "forgotten password" (Accounts::AccessLink): the member is not left waiting for nothing.
    it "sends the password link, not an invitation, when the email already has an account" do
      user = create(:user, person: create(:person, email: "taken@example.com"), email_address: "taken@example.com")

      expect { post account_activations_path, params: { email_address: " Taken@example.com " } }
        .to have_enqueued_mail(PasswordsMailer, :reset).with(user)
        .and not_have_enqueued_mail(AccountActivationMailer, :invite)
      expect(flash[:info]).to eq(I18n.t("account_activations.create.sent_generic"))
    end
  end

  describe "GET /account_activations/:token/edit" do
    it "names the member and masks the email so they can check it is them" do
      get edit_account_activation_path(token)

      expect(response.body).to include("Léa", "l***@example.com")
    end

    it "refuses an expired link" do
      token
      travel 8.days do
        get edit_account_activation_path(token)
      end

      expect(response).to redirect_to(new_account_activation_path)
    end

    it "refuses a link sent before the email was corrected" do
      token
      person.update!(email: "lea.new@example.com")

      get edit_account_activation_path(token)

      expect(response).to redirect_to(new_account_activation_path)
    end
  end

  describe "the newsletter box" do
    it "comes ticked from a sign-up that asked for the newsletter, and subscribes on activation" do
      mail = AccountActivationMailer.invite(person, newsletter: true)
      path = URI(mail.text_part.body.to_s[%r{https?://\S+/account_activations/\S+}]).request_uri

      get path
      expect(Nokogiri::HTML(response.body).at_css("input[type=checkbox][name=newsletter]")["checked"]).to be_present

      expect { patch account_activation_path(token), params: valid_params.merge(newsletter: "1") }
        .to change(NewsletterSubscriber.subscribed, :count).by(1)
      expect(NewsletterSubscriber.last).to have_attributes(email: person.email, person: person, source: "web")
    end

    it "is not ticked from an ordinary link, and subscribes nobody when left empty" do
      get edit_account_activation_path(token)
      expect(Nokogiri::HTML(response.body).at_css("input[type=checkbox][name=newsletter]")["checked"]).to be_nil

      expect { patch account_activation_path(token), params: valid_params }.not_to change(NewsletterSubscriber, :count)
    end
  end

  describe "PATCH /account_activations/:token" do
    it "creates the account on the record's email, records consent and signs the member in" do
      expect { patch account_activation_path(token), params: valid_params }.to change(User, :count).by(1)

      user = person.reload.user
      expect(user).to have_attributes(email_address: "lea@example.com", system_role: "no_role")
      expect(user.terms_accepted_at).to be_present
      expect(user.privacy_accepted_at).to be_present
      expect(response).to redirect_to(user_path)
    end

    it "is single use" do
      patch account_activation_path(token), params: valid_params
      delete session_path

      expect { patch account_activation_path(token), params: valid_params }.not_to change(User, :count)
      expect(response).to redirect_to(new_account_activation_path)
    end

    it "requires accepting the terms and the privacy policy" do
      expect do
        patch account_activation_path(token), params: valid_params.except(:terms, :privacy)
      end.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "refuses a password under 10 characters" do
      expect do
        patch account_activation_path(token), params: valid_params.merge(password: "abcdefgh9", password_confirmation: "abcdefgh9")
      end.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects mismatching passwords" do
      expect do
        patch account_activation_path(token), params: valid_params.merge(password_confirmation: "autre-chose")
      end.not_to change(User, :count)

      expect(response).to have_http_status(:unprocessable_content)
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("form [role=alert]").text).to start_with("Confirmation du mot de passe")
      expect(page.css("input[name=terms][checked], input[name=privacy][checked]").size).to eq(2)
    end
  end
end
