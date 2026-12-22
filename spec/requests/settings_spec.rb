# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Settings", type: :request do
  describe "GET /settings" do
    let(:user) { create(:user) }

    before { login_as(user) }

    it "renders the settings page" do
      get settings_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("settings.show.page_title"))
    end

    it "offers to close the account, except to the team" do
      get settings_path
      expect(response.body).to include(I18n.t("settings.show.destroy_account_cta"))

      login_as(create(:user, :volunteer))
      get settings_path
      expect(response.body).not_to include(I18n.t("settings.show.destroy_account_cta"))
    end

    it "redirects guests to sign in" do
      logout
      get settings_path
      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "PATCH /settings" do
    let(:user) { create(:user) }

    before { login_as(user) }

    def patch_settings(params)
      patch settings_path, params: params
    end

    it "updates preferences, redirects to settings, and shows the notice" do
      person = user.person

      patch_settings(
        {
        user: {
          image_rights: person.image_rights ? "1" : "0",
          newsletter_subscribed: person.newsletter_subscribed? ? "1" : "0",
          get_involved: person.get_involved ? "1" : "0",
          dyslexic_font: person.dyslexic_font ? "1" : "0"
        }
      }
      )

      expect(response).to redirect_to(settings_path)
      expect(response).to have_http_status(:see_other)
      follow_redirect!
      expect(response.body).to include(I18n.t("settings.update.saved_notice"))
    end

    it "saves one switch at a time and leaves the others alone" do
      user.person.update_columns(image_rights: true, get_involved: false, dyslexic_font: false) # rubocop:disable Rails/SkipsModelValidations

      patch_settings(user: { get_involved: "1" })

      expect(user.person.reload).to have_attributes(get_involved: true, image_rights: true, dyslexic_font: false)
    end

    it "shows each preference as a switch that sends the opposite value" do
      user.person.update_columns(image_rights: true, get_involved: false) # rubocop:disable Rails/SkipsModelValidations

      get settings_path

      switches = Nokogiri::HTML(response.body).css("#preferences button[role=switch]")
      states = switches.to_h { |button| [ button["id"], [ button["aria-checked"], button.ancestors("form").first.at_css("input[name^='user[']")["value"] ] ] }
      expect(states.size).to eq(4)
      expect(states).to include("preference_image_rights" => %w[true 0], "preference_get_involved" => %w[false 1])
    end

    it "subscribes to the newsletter, then unsubscribes" do
      patch_settings(user: { newsletter_subscribed: "1" })
      expect(User.find(user.id).newsletter_subscribed).to be(true)

      patch_settings(user: { newsletter_subscribed: "0" })
      expect(User.find(user.id).newsletter_subscribed).to be(false)
    end

    it "never changes the login email outside the verification-code flow" do
      original_email = user.email_address

      patch_settings(user: { email_address: "bypass-#{user.id}@example.com", dyslexic_font: "1" })

      expect(response).to redirect_to(settings_path)
      expect(user.reload.email_address).to eq(original_email)
      expect(user.pending_email_address).to be_nil
    end
  end

  describe "changing the login email" do
    let(:user) { create(:user) }
    let(:new_email) { "new-#{user.id}@example.com" }

    before { login_as(user) }

    def email_change(step, email: nil, code: nil, turbo: true)
      params = { email_change: step, email_verification_code: code, user: ({ email_address: email } if email) }
      patch settings_path, params: params.compact, headers: turbo ? { "Accept" => Mime[:turbo_stream].to_s } : {}
    end

    # The modal stays open only if the response leaves the section around it alone.
    def expect_only_the_modal_content
      expect(response.body).to include(%(target="#{ProfileSectionDomIds::EMAIL_CHANGE}"))
      expect(response.body).not_to include(%(target="#{ProfileSectionDomIds::ACCOUNT_SECTION}"))
    end

    def start_change(email: new_email, sent_at: Time.current)
      user.store_email_change_request!(new_email: email, code: "123456")
      user.update!(email_change_code_sent_at: sent_at)
    end

    it "says at once that the address belongs to another person's record, before any code is sent" do
      user.person.update!(email: user.email_address)
      create(:person, email: new_email)

      expect { email_change("request", email: new_email) }.not_to have_enqueued_mail

      expect(response.body).to include(I18n.t("settings.update.email_change_error_taken"))
      expect(user.reload.pending_email_address).to be_nil
    end

    it "sends a code to the new address and asks for it in the same modal" do
      ActionMailer::Base.deliveries.clear

      email_change("request", email: " #{new_email.upcase} ")

      expect(response).to have_http_status(:ok)
      expect_only_the_modal_content
      expect(response.body).to include("email_verification_code", new_email)
      expect(user.reload).to have_attributes(pending_email_address: new_email, email_change_code_digest: be_present)
      expect(user.email_address).not_to eq(new_email)
      expect(ActionMailer::Base.deliveries.last.to).to eq([ new_email ])
    end

    it "shows the error next to the typed address, which is kept" do
      taken = create(:user).email_address

      { "not-an-email" => "invalid", taken => "taken", user.email_address => "unchanged" }.each do |address, error|
        email_change("request", email: address)

        expect(response).to have_http_status(:unprocessable_content)
        expect_only_the_modal_content
        expect(response.body).to include(CGI.escapeHTML(I18n.t("settings.update.email_change_error_#{error}")), %(value="#{address}"))
      end
      expect(user.reload.pending_email_address).to be_nil
    end

    it "changes the email only with the right code" do
      start_change

      email_change("confirm", code: "000000")
      expect(response).to have_http_status(:unprocessable_content)
      expect_only_the_modal_content
      expect(response.body).to include("email_verification_code", CGI.escapeHTML(I18n.t("settings.update.email_change_error_invalid_code")))
      expect(user.reload.email_address).not_to eq(new_email)

      email_change("confirm", code: "123456")
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(target="#{ProfileSectionDomIds::ACCOUNT_SECTION}"))
      expect(user.reload).to have_attributes(email_address: new_email, pending_email_address: nil,
                                             email_change_code_digest: nil, email_change_code_sent_at: nil)
    end

    it "warns the old address and signs out the other devices, not this one" do
      old_email = user.email_address
      other_device = user.sessions.create!(user_agent: "phone", ip_address: "10.0.0.2")
      start_change

      expect { email_change("confirm", code: "123456") }
        .to have_enqueued_mail(UserMailer, :login_email_changed).with(user, old_email, by_staff: false)

      expect(Session.exists?(other_device.id)).to be(false)
      expect(user.sessions.count).to eq(1)
      get settings_path
      expect(response).to have_http_status(:ok)
    end

    it "refuses even the right code after 5 wrong ones" do
      start_change

      5.times { email_change("confirm", code: "000000") }
      email_change("confirm", code: "123456")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(CGI.escapeHTML(I18n.t("settings.update.email_change_error_too_many")))
      expect(user.reload.email_address).not_to eq(new_email)
    end

    it "stops sending codes after 10 requests" do
      10.times { email_change("request", email: new_email) }

      expect { email_change("request", email: "stranger@example.com") }.not_to change { ActionMailer::Base.deliveries.size }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "goes back to the address, still filled in, when the code has expired" do
      start_change(sent_at: 16.minutes.ago)

      email_change("confirm", code: "123456")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(CGI.escapeHTML(I18n.t("settings.update.email_change_error_expired")), %(value="#{new_email}"))
      expect(user.reload.email_address).not_to eq(new_email)
    end

    it "asks for the code again when the member comes back from their inbox" do
      get settings_path
      expect(response.body).not_to include("email_verification_code")

      start_change
      get settings_path
      expect(response.body).to include("email_verification_code", new_email)
    end

    it "can start over with another address" do
      start_change

      email_change("restart")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("new_email_address")
      expect(user.reload.pending_email_address).to be_nil
    end

    it "keeps the address and waits for no code when the email cannot be sent" do
      allow(UserMailer).to receive(:email_change_verification).and_raise(StandardError, "smtp down")

      email_change("request", email: new_email)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(%(value="#{new_email}"))
      expect(user.reload.pending_email_address).to be_nil
    end

    it "works without Turbo" do
      email_change("request", email: new_email, turbo: false)
      expect(response).to redirect_to(settings_path)
      expect(user.reload.pending_email_address).to eq(new_email)

      email_change("confirm", code: "000000", turbo: false)
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload.email_address).not_to eq(new_email)
    end

    it "moves the contact address and the newsletter when they were the login address" do
      user.person.update_columns(email: user.email_address, first_name: "") # rubocop:disable Rails/SkipsModelValidations
      subscriber = create(:newsletter_subscriber, :subscribed, email: user.email_address, person: user.person)
      start_change

      email_change("confirm", code: "123456")

      expect(response).to have_http_status(:ok)
      expect(user.person.reload.email).to eq(new_email)
      expect(subscriber.reload).to have_attributes(email: new_email, subscribed: true)
    end

    it "leaves the newsletter subscription alone" do
      subscriber = NewsletterSubscriber.find_or_initialize_by(email: user.person.email)
      subscriber.update!(person: user.person, subscribed: true)

      email_change("request", email: new_email)

      expect(subscriber.reload.subscribed).to be(true)
    end
  end
end
