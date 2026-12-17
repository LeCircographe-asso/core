# frozen_string_literal: true

require "rails_helper"

RSpec.describe "User profile (users#show)", type: :request do
  describe "GET /users/:id" do
    let(:person_without_membership) { create(:person, :without_membership, first_name: "Ada", last_name: "Lovelace") }
    let(:user) { create(:user, person: person_without_membership) }

    before { login_as(user) }

    it "greets the member, with one profile picture in the header, for phones only" do
      get user_path(user)

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("h1").text.squish).to eq(I18n.t("users.space.greeting", first_name: "Ada"))
      header_pictures = page.css("nav a[href='#{user_path(user)}'] img")
      expect(header_pictures.size).to eq(1)
      expect(header_pictures.first.ancestors("div").first["class"]).to include("min-[844px]:hidden!")
    end

    it "shows adhesion CTA for a user without membership history" do
      get user_path(user)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('id="overview"')
      expect(response.body).to include('id="contact"')
      expect(response.body).not_to include('id="account"')
      expect(response.body).to include(faq_path)
      expect(response.body).to include("Adhérer")
      expect(response.body).to include(adhesion_path)
      expect(response.body).to include("Pas d'adhésion en cours")
      expect(response.body).not_to include("Renouveler mon adhésion")
      expect(response.body).to include(I18n.t("users.space.membership_card_settings_link"))
    end

    it "shows renewal CTA and lapsed copy when the last membership is over" do
      create(:membership, person: person_without_membership, membership_type: create(:membership_type, :basic),
                          started_at: 2.years.ago, ended_at: 1.month.ago, status: :expired)

      get user_path(user)
      expect(response.body).to include("Adhésion terminée")
      expect(response.body).to include("Renouveler mon adhésion")
      expect(response.body).to include("Fin de la dernière adhésion")
    end

    it "shows active membership and cotisation summary for a circus member" do
      circus_person = create(:person, :with_circus_membership)
      circus_user = create(:user, person: circus_person)
      login_as(circus_user)

      get user_path(circus_user)
      expect(response.body).to include("Adhésion active")
      expect(response.body).to include("Cotisations actives")
      expect(response.body).to include("Aucune cotisation active")
      expect(response.body).to match(/Adhésion valable jusqu/)
      expect(response.body).not_to include("Renouveler mon adhésion")
    end

    it "links privileged users to the administration area" do
      staff_person = create(:person)
      staff_user = create(:user, :admin, person: staff_person)
      login_as(staff_user)

      get user_path(staff_user)
      expect(response.body).to include("Espace administration")
      expect(response.body).to include(admin_root_path)
    end

    it "does not show the administration link to standard visitors" do
      get user_path(user)
      expect(response.body).not_to include("Espace administration")
    end
  end

  describe "PATCH /users/:id" do
    let(:person_without_membership) { create(:person, :without_membership, phone: nil, address: nil) }
    let(:user) { create(:user, person: person_without_membership) }

    before { login_as(user) }

    it "updates postal coordinates and lands on the contact section" do
      patch user_path(user), params: {
        user: {
          phone: "0612345678",
          address: "1 rue du Cirque",
          zip_code: "75001",
          town: "Paris",
          country: "France"
        }
      }

      expect(response).to be_redirect
      expect(response.location).to end_with("#{user_path(user)}#contact")
      follow_redirect!
      expect(response.body).to include(I18n.t("users.update.coordinates_updated"))

      person_without_membership.reload
      expect(person_without_membership.phone).to eq("0612345678")
      expect(person_without_membership.address).to eq("1 rue du Cirque")
      expect(person_without_membership.zip_code).to eq("75001")
      expect(person_without_membership.town).to eq("Paris")
      expect(person_without_membership.country).to eq("France")
    end

    it "returns turbo-stream replacements for the contact section and flash" do
      patch user_path(user),
            params: {
              user: {
                phone: "0612345678",
                address: "1 rue du Cirque",
                zip_code: "75001",
                town: "Paris",
                country: "France"
              }
            },
            headers: { "Accept" => Mime[:turbo_stream].to_s }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq(Mime[:turbo_stream])
      expect(response.body).to include(%(target="#{ProfileSectionDomIds::CONTACT_SECTION}"))
      # "replace" would remove the place where the next message goes.
      expect(response.body).to include(%(action="update" target="#{ProfileSectionDomIds::FLASH_FRAME}"))

      # Same section as on the page: it used to change its looks after a save.
      section = ->(html, root) { Nokogiri::HTML(html).at_css("#{root} #contact").css("[class]").pluck("class") }
      streamed = section.call(Nokogiri::HTML(response.body).at_css("template").inner_html, "turbo-frame")
      expect(Nokogiri::HTML(response.body).at_css("[target=welcome_banner] template").inner_html).to include("line-through")

      get user_path(user)
      expect(section.call(response.body, "turbo-frame")).to eq(streamed)
    end
  end

  it "keeps the coordinates form open, with what was typed, when the save is refused" do
    create(:person, phone: "0611111111")
    user = create(:user)
    login_as(user)

    patch user_path(user), params: { user: { phone: "0611111111", address: "1 rue du Cirque" } },
                           headers: { "Accept" => Mime[:turbo_stream].to_s }

    section = Nokogiri::HTML(Nokogiri::HTML(response.body).at_css("template").inner_html)
    expect(response).to have_http_status(:unprocessable_content)
    expect(section.at_css("#contact")["data-section-edit-editing-value"]).to eq("true")
    expect(section.at_css("[role=alert]").text).to include("Téléphone")
    expect(section.at_css("input[name='user[address]']")["value"]).to eq("1 rue du Cirque")
    expect(user.person.reload.address).not_to eq("1 rue du Cirque")
  end

  describe "DELETE /users/:id (close own account)" do
    it "closes a member's web account, keeps the member record and refuses sign-in" do
      user = create(:user)
      login_as(user)

      delete user_path(user)

      expect(response).to redirect_to(root_path)
      expect(user.reload).to be_deleted
      expect(user.person.reload.deleted_at).to be_nil

      logout
      post session_path, params: { email_address: user.email_address, password: "piste-aux-etoiles-42" }
      expect(user.sessions.reload).to be_empty
    end

    it "refuses to close a staff account" do
      volunteer = create(:user, system_role: :volunteer)
      login_as(volunteer)

      delete user_path(volunteer)

      expect(response).to redirect_to(settings_path)
      expect(volunteer.reload).not_to be_deleted
    end
  end
end
