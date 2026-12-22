# frozen_string_literal: true

require "rails_helper"

# Public sign-up creates the member record and emails the activation link (happy_path_flows.md §2 and §9).
RSpec.describe "Registrations", type: :request do
  let(:params) { { signup: { first_name: "Jeanne", last_name: "Dupont", email: " Jeanne@Example.com ", newsletter_subscribed: "1" } } }

  describe "GET /registration/new" do
    it "shows the form" do
      get new_registration_path

      expect(response).to have_http_status(:success)
    end

    it "sends signed-in users home" do
      login_as(create(:user))

      get new_registration_path

      expect(response).to redirect_to(root_path)
    end
  end

  describe "POST /registration" do
    it "creates the record with the normalized email and sends one email: the activation link, which remembers the newsletter box" do
      expect { post registration_path, params: params }.to change(Person, :count).by(1)
        .and have_enqueued_mail(AccountActivationMailer, :invite).with(an_instance_of(Person), newsletter: true)
        .and not_have_enqueued_mail(NewsletterMailer)
        .and not_change(NewsletterSubscriber, :count)

      person = Person.find_by!(email: "jeanne@example.com")
      expect(person).to have_attributes(first_name: "Jeanne", last_name: "Dupont", user: nil)
      expect(person.account_invitation_sent_at).to be_present
      expect(response).to redirect_to(new_session_path)
      expect(flash[:info]).to eq(I18n.t("registrations.create.check_your_inbox"))
    end

    it "shows the message on the sign-in page, which loads once and keeps it until closed" do
      post registration_path, params: params
      follow_redirect!

      expect(response.body).to include(CGI.escapeHTML(I18n.t("registrations.create.check_your_inbox")))
      expect(response.body).to include('data-flash-duration-value="0"')
      expect(response.body).not_to include("turbo-visit-control")
    end

    it "never rewrites an existing record from the anonymous form and only resends the link" do
      person = create(:person, first_name: "Jeanne", last_name: "Martin", email: "jeanne@example.com")

      expect { post registration_path, params: params }.to have_enqueued_mail(AccountActivationMailer, :invite).with(person, newsletter: true)

      expect(Person.where(email: "jeanne@example.com").count).to eq(1)
      expect(person.reload.last_name).to eq("Martin")
      expect(flash[:info]).to eq(I18n.t("registrations.create.check_your_inbox"))
    end

    # Decision of 2026-12-22: same rule as "forgotten password" and "activate my space" (Accounts::AccessLink).
    it "answers the same and sends the password link when the email already has an account" do
      user = create(:user, person: create(:person, email: "jeanne@example.com"), email_address: "jeanne@example.com")

      expect { post registration_path, params: params }
        .to have_enqueued_mail(PasswordsMailer, :reset).with(user)
        .and not_have_enqueued_mail(AccountActivationMailer, :invite)
        .and not_change(Person, :count)

      expect(response).to redirect_to(new_session_path)
      expect(flash[:info]).to eq(I18n.t("registrations.create.check_your_inbox"))
    end

    it "accepts 30 sign-ups an hour from one network, then refuses" do
      30.times { |i| post registration_path, params: { signup: params[:signup].merge(email: "person#{i}@example.com") } }

      expect(Person.where("email LIKE ?", "person%@example.com").count).to eq(30)

      expect do
        post registration_path, params: { signup: params[:signup].merge(email: "late@example.com") }
      end.not_to change(Person, :count)
      expect(response).to redirect_to(new_registration_path)
      expect(flash[:alert]).to eq(I18n.t("registrations.rate_limited_alert"))
    end

    it "shows validation errors without creating anything" do
      expect do
        post registration_path, params: { signup: { first_name: "", last_name: "Dupont", email: "not-an-email" } }
      end.not_to change(Person, :count)

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "with public registration disabled" do
    around do |example|
      previous = Rails.application.config.x.public_registration_enabled
      Rails.application.config.x.public_registration_enabled = false
      example.run
    ensure
      Rails.application.config.x.public_registration_enabled = previous
    end

    it "redirects GET /registration/new home with a notice" do
      get new_registration_path

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq(I18n.t("registrations.disabled_notice"))
    end

    it "creates nothing on POST" do
      expect { post registration_path, params: params }.not_to change(Person, :count)

      expect(response).to redirect_to(root_path)
    end
  end
end
