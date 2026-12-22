# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Passwords", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  describe "GET /passwords/new" do
    it "renders the reset request page" do
      get new_password_path

      expect(response).to have_http_status(:ok)
    end
  end

  describe "POST /passwords" do
    it "enqueues a reset email for an existing account" do
      user = create(:user)

      expect do
        post passwords_path, params: { email_address: user.email_address }
      end.to have_enqueued_mail(PasswordsMailer, :reset).with(user)

      expect(response).to redirect_to(new_session_path)
    end

    it "finds the account whatever the case or spacing of the typed email" do
      user = create(:user, email_address: "lea@example.com")

      expect do
        post passwords_path, params: { email_address: "  Lea@Example.com " }
      end.to have_enqueued_mail(PasswordsMailer, :reset).with(user)
    end

    it "tells a closed account so by email, with the same answer on the page and no link to reset" do
      user = create(:user)
      user.archive!

      expect do
        post passwords_path, params: { email_address: user.email_address }
      end.to have_enqueued_mail(PasswordsMailer, :account_closed).with(user)
      expect(flash[:info]).to eq(I18n.t("passwords.create.reset_instructions_sent_generic"))
      body = PasswordsMailer.account_closed(user).text_part.body.decoded
      expect(body).to include("fermé", contact_path)
      expect(body).not_to include("/passwords/")
    end

    it "counts requests apart from password changes" do
      user = create(:user)
      4.times { post passwords_path, params: { email_address: "missing@example.com" } }
      7.times { patch password_path(user.generate_token_for(:password_reset)), params: { password: "" } }
      expect(response).to have_http_status(:unprocessable_content) # 11 in all: one shared count would refuse

      post passwords_path, params: { email_address: user.email_address }
      expect(response).to redirect_to(new_session_path)
    end

    it "sends the activation link to a member without an account, with the same answer" do
      person = create(:person, email: "sans-compte@example.com")

      expect do
        post passwords_path, params: { email_address: person.email }
      end.to have_enqueued_mail(AccountActivationMailer, :invite).with(person)

      expect(response).to redirect_to(new_session_path)
    end

    it "does not reveal unknown email addresses" do
      expect do
        post passwords_path, params: { email_address: "missing@example.com" }
      end.not_to have_enqueued_mail(PasswordsMailer, :reset)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "GET /passwords/:token/edit" do
    # Régression : le formulaire pointait vers /passwords?token=… (aucune route PATCH → 404),
    # invisible tant que les specs appelaient password_path directement.
    it "submits the form to the token-scoped update route" do
      user = create(:user)
      token = user.generate_token_for(:password_reset)

      get edit_password_path(token)

      form_action = Nokogiri::HTML(response.body).at_css("form input[name='password']").ancestors("form").first["action"]
      expect(form_action).to eq(password_path(token))
    end
  end

  describe "PATCH /passwords/:token" do
    it "updates the password with a valid token" do
      user = create(:user, password: "old-password", password_confirmation: "old-password")
      token = user.generate_token_for(:password_reset)

      patch password_path(token), params: {
        password: "new-password",
        password_confirmation: "new-password"
      }

      expect(response).to redirect_to(new_session_path)
      expect(user.reload.authenticate("new-password")).to eq(user)
    end

    it "renders edit when password confirmation is invalid" do
      user = create(:user)
      token = user.generate_token_for(:password_reset)

      patch password_path(token), params: {
        password: "new-password",
        password_confirmation: "different"
      }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "accepts the 7-day link of a welcome email, once" do
      user = create(:user)
      token = user.generate_token_for(:account_setup)

      travel 6.days do
        patch password_path(token), params: { password: "new-password", password_confirmation: "new-password" }
        expect(response).to redirect_to(new_session_path)

        get edit_password_path(token)
        expect(response).to redirect_to(new_password_path)
      end
    end

    it "refuses an empty password instead of announcing a change" do
      user = create(:user)

      expect { patch password_path(user.generate_token_for(:password_reset)), params: { password: "", password_confirmation: "" } }
        .not_to have_enqueued_mail(PasswordsMailer, :changed)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Mot de passe doit être rempli")
    end

    it "refuses a common password" do
      user = create(:user)

      patch password_path(user.generate_token_for(:password_reset)), params: { password: "azertyuiop123", password_confirmation: "azertyuiop123" }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(CGI.escapeHTML(I18n.t("activerecord.errors.models.user.attributes.password.too_common")))
    end

    it "redirects invalid tokens to the reset request page" do
      patch password_path("invalid-token"), params: {
        password: "new-password",
        password_confirmation: "new-password"
      }

      expect(response).to redirect_to(new_password_path)
    end
  end

  describe "POST /passwords/request_reset" do
    it "enqueues a reset email for the signed-in user" do
      user = create(:user)
      login_as(user)

      expect do
        post request_reset_passwords_path
      end.to have_enqueued_mail(PasswordsMailer, :reset).with(user)

      expect(response).to redirect_to(user_path)
    end

    it "does nothing on a plain link: a GET is not a request" do
      login_as(create(:user))

      expect { get "/passwords/request_reset" }.not_to have_enqueued_mail
    end

    it "stops after three requests in a quarter of an hour" do
      login_as(create(:user))

      expect { 4.times { post request_reset_passwords_path } }.to have_enqueued_mail(PasswordsMailer, :reset).exactly(3).times
    end

    it "redirects guests to sign in" do
      post request_reset_passwords_path

      expect(response).to redirect_to(new_session_path)
    end
  end
end
