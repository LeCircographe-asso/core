# frozen_string_literal: true

require "rails_helper"

# docs/domain/happy_path_flows.md §10
RSpec.describe "Continuer avec Google", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before { FeatureFlag.switch!(:google_sign_in, enabled: true, by: nil) }

  def google_callback
    get google_callback_path
  end

  def signed_in?(user)
    Session.exists?(user_id: user.id)
  end

  describe "the google_sign_in switch" do
    it "keeps the button hidden and refuses Google's answer while it is off" do
      FeatureFlag.switch!(:google_sign_in, enabled: false, by: nil)
      user = create(:user, email_address: "lea@example.com")
      mock_google_auth(email: "lea@example.com")

      get new_session_path
      expect(response.body).not_to include(I18n.t("sessions.new.google"))

      google_callback
      expect(response).to redirect_to(new_session_path)
      expect(flash[:alert]).to eq(I18n.t("google_sign_in.disabled"))
      expect(signed_in?(user)).to be(false)
    end

    it "shows the button as a POST form when it is on" do
      get new_session_path

      expect(response.body).to include(I18n.t("sessions.new.google"))
      expect(response.body).to include('action="/auth/google_oauth2"')
    end
  end

  describe "an account already linked to this Google identity" do
    it "signs in, whatever the Google email has become" do
      user = create(:user, email_address: "lea@example.com", provider: "google_oauth2", uid: "google-uid-1")
      mock_google_auth(email: "lea.new@gmail.com", uid: "google-uid-1")

      google_callback

      expect(signed_in?(user)).to be(true)
      expect(response).to redirect_to(user_path(user))
    end

    it "refuses a closed account" do
      user = create(:user, provider: "google_oauth2", uid: "google-uid-1")
      user.archive!
      mock_google_auth(email: user.email_address, uid: "google-uid-1")

      google_callback

      expect(signed_in?(user)).to be(false)
      expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.account_closed"))
    end
  end

  describe "an account whose login email is the Google email" do
    it "links Google, tells the account by email and signs in" do
      user = create(:user, email_address: "lea@example.com")
      mock_google_auth(email: "Lea@Example.com")

      expect { google_callback }.to have_enqueued_mail(UserMailer, :google_linked).with(user, "lea@example.com")

      expect(user.reload).to have_attributes(provider: "google_oauth2", uid: "google-uid-1")
      expect(signed_in?(user)).to be(true)
    end

    it "lets a staff account in too, to its dashboard" do
      admin = create(:user, :admin, email_address: "benevole.admin@gmail.com")
      mock_google_auth(email: "benevole.admin@gmail.com")

      google_callback

      expect(signed_in?(admin)).to be(true)
      expect(response).to redirect_to(admin_dashboard_index_path)
    end

    it "refuses when the account is already linked to another Google identity" do
      user = create(:user, email_address: "lea@example.com", provider: "google_oauth2", uid: "other-uid")
      mock_google_auth(email: "lea@example.com")

      google_callback

      expect(signed_in?(user)).to be(false)
      expect(user.reload.uid).to eq("other-uid")
      expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.other_google_account"))
    end

    it "refuses a closed account and links nothing" do
      user = create(:user, email_address: "lea@example.com")
      user.archive!
      mock_google_auth(email: "lea@example.com")

      google_callback

      expect(user.reload.uid).to be_nil
      expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.account_closed"))
    end
  end

  it "refuses an email that Google has not verified, and creates nothing" do
    create(:person, email: "lea@example.com")
    mock_google_auth(email: "lea@example.com", email_verified: false)

    expect { google_callback }.not_to change(User, :count)

    expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.unverified_email"))
    expect(session[:google_identity]).to be_nil
  end

  describe "a record (Person) with this email and no account" do
    let!(:person) { create(:person, first_name: "Léa", email: "lea@example.com") }

    before { mock_google_auth(email: "lea@example.com") }

    it "asks for consent before creating anything" do
      expect { google_callback }.not_to change(User, :count)
      expect(response).to redirect_to(new_google_account_path)

      follow_redirect!
      expect(response.body).to include("Bonjour Léa")
      expect(response.body).not_to include(I18n.t("google_accounts.new.other_address"))
    end

    it "creates the account on that record, with the consent dated, and signs in" do
      google_callback
      freeze_time do
        post google_account_path, params: { terms: "1", privacy: "1" }

        user = person.reload.user
        expect(user).to have_attributes(email_address: "lea@example.com", system_role: "no_role", provider: "google_oauth2",
                                        uid: "google-uid-1", terms_accepted_at: Time.current, privacy_accepted_at: Time.current)
        expect(signed_in?(user)).to be(true)
        expect(response).to redirect_to(user_path(user))
      end
      expect(Person.where(email: "lea@example.com").count).to eq(1)
      expect(session[:google_identity]).to be_nil
    end

    it "creates nothing without the consent" do
      google_callback

      expect { post google_account_path, params: { terms: "1" } }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "works while public sign-up is closed, as the activation link does" do
      FeatureFlag.switch!(:public_registration, enabled: false, by: nil)
      google_callback

      post google_account_path, params: { terms: "1", privacy: "1" }

      expect(person.reload.user).to be_present
    end
  end

  it "refuses an archived record" do
    create(:person, email: "lea@example.com").archive!
    mock_google_auth(email: "lea@example.com")

    google_callback

    expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.archived_record"))
  end

  it "refuses a record whose account signs in with another address" do
    person = create(:person, email: "lea@example.com")
    create(:user, person: person, email_address: "lea.login@example.com")
    mock_google_auth(email: "lea@example.com")

    google_callback

    expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.other_login_email"))
  end

  describe "an unknown email" do
    before { mock_google_auth(email: "nouvelle@gmail.com", first_name: "Nina", last_name: "Rossi") }

    it "offers to sign in with another address, then to link this Google to that account" do
      user = create(:user, email_address: "nina.asso@example.com")
      google_callback
      follow_redirect!
      expect(response.body).to include(I18n.t("google_accounts.new.other_address"))
      expect(response.body).to include('data-confirm-ignore="true"') # no generic "are you sure" on this button

      delete google_account_path
      expect(response).to redirect_to(new_session_path)

      post session_path, params: { email_address: user.email_address, password: "piste-aux-etoiles-42" }
      expect(response).to redirect_to(offer_google_link_path)
      login_as(user) # request specs read the session from login_as, not from the cookie
      follow_redirect!
      expect(response.body).to include("nouvelle@gmail.com", "nina.asso@example.com")

      expect { post accept_google_link_path }.to have_enqueued_mail(UserMailer, :google_linked).with(user, "nouvelle@gmail.com")
      expect(user.reload).to have_attributes(email_address: "nina.asso@example.com", uid: "google-uid-1")
      expect(Person.where(email: "nouvelle@gmail.com")).not_to exist
    end

    it "links nothing when the offer is declined" do
      user = create(:user, email_address: "nina.asso@example.com")
      google_callback
      delete google_account_path
      post session_path, params: { email_address: user.email_address, password: "piste-aux-etoiles-42" }
      login_as(user)

      delete decline_google_link_path

      expect(user.reload.uid).to be_nil
      expect(response).to redirect_to(user_path(user))
      get offer_google_link_path
      expect(response).to redirect_to(user_path(user))
    end

    it "creates the record and the account after consent" do
      google_callback

      expect { post google_account_path, params: { terms: "1", privacy: "1" } }
        .to change(Person, :count).by(1).and change(User, :count).by(1)

      person = Person.find_by(email: "nouvelle@gmail.com")
      expect(person).to have_attributes(first_name: "Nina", last_name: "Rossi")
      expect(signed_in?(person.user)).to be(true)
    end

    it "refuses while public sign-up is closed" do
      FeatureFlag.switch!(:public_registration, enabled: false, by: nil)

      google_callback

      expect(response).to redirect_to(new_session_path)
      expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.registration_closed"))
    end

    it "sends back to the sign-in page when the confirmation waited too long" do
      google_callback

      travel 16.minutes do
        post google_account_path, params: { terms: "1", privacy: "1" }
      end

      expect(response).to redirect_to(new_session_path)
      expect(flash[:alert]).to eq(I18n.t("google_sign_in.refusals.expired"))
      expect(Person.where(email: "nouvelle@gmail.com")).not_to exist
    end
  end

  it "comes back to the sign-in page with a message when Google is cancelled" do
    mock_google_failure

    google_callback

    expect(response).to redirect_to(new_session_path)
    expect(flash[:alert]).to eq(I18n.t("google_sign_in.failure_alert"))
  end

  it "shows the button on the sign-up page too" do
    get new_registration_path

    expect(response.body).to include(I18n.t("sessions.new.google"), 'action="/auth/google_oauth2"')
  end

  describe "the settings of a signed-in account" do
    let(:user) { create(:user, email_address: "lea.asso@example.com") }

    before { login_as(user) }

    it "links a Google account whose address differs, and says so by email" do
      get settings_path
      expect(response.body).to include(I18n.t("settings.show.google_link_cta"))

      mock_google_auth(email: "lea.perso@gmail.com")
      expect { google_callback }.to have_enqueued_mail(UserMailer, :google_linked).with(user, "lea.perso@gmail.com")

      expect(response).to redirect_to(settings_path)
      expect(user.reload).to have_attributes(email_address: "lea.asso@example.com", uid: "google-uid-1")
    end

    it "refuses a Google account already linked to another account" do
      create(:user, provider: "google_oauth2", uid: "google-uid-1")
      mock_google_auth(email: "lea.perso@gmail.com")

      google_callback

      expect(user.reload.uid).to be_nil
      expect(flash[:alert]).to eq(I18n.t("google_links.refusals.taken"))
    end

    it "removes Google, even with the switch off" do
      user.update!(provider: "google_oauth2", uid: "google-uid-1")
      FeatureFlag.switch!(:google_sign_in, enabled: false, by: nil)
      get settings_path
      expect(response.body).to include(I18n.t("settings.show.google_unlink_cta"))

      delete google_link_path

      expect(user.reload).to have_attributes(provider: nil, uid: nil)
      expect(response).to redirect_to(settings_path)
    end
  end
end
