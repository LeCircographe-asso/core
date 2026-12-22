# frozen_string_literal: true

require "rails_helper"

RSpec.describe "User profile (users#show)", type: :request do
  describe "GET /users/:id" do
    let(:person_without_membership) { create(:person, :without_membership, first_name: "Ada", last_name: "Lovelace") }
    let(:user) { create(:user, person: person_without_membership) }

    before { login_as(user) }

    it "names the member on the card, with one profile picture in the header, for phones only" do
      get user_path

      page = Nokogiri::HTML(response.body)
      expect(page.at_css(".member-card h2").text.squish).to eq("Ada Lovelace")
      header_pictures = page.css("nav a[href='#{user_path}'] img")
      expect(header_pictures.size).to eq(1)
      expect(header_pictures.first.ancestors("div").first["class"]).to include("min-[844px]:hidden!")
    end

    it "points a user without membership history to the membership page" do
      get user_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('id="overview"')
      expect(response.body).to include('id="contact"')
      expect(response.body).not_to include('id="account"')
      expect(response.body).to include(faq_path)
      expect(response.body).to include("Adhérer")
      expect(response.body).to include(adhesion_path)
      expect(Nokogiri::HTML(response.body).at_css("[id^=membership-status-]").text).to include(I18n.t("users.space.none"))
      expect(response.body).not_to include(I18n.t("users.space.to_renew"))

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("main header a[href='#{settings_path}']")).to be_present
      expect(page.at_css("main header a[aria-current='page']")["href"]).to eq(user_path)
    end

    it "says a finished membership is to renew, without a button: it is done on site" do
      create(:membership, person: person_without_membership, membership_type: create(:membership_type, :basic),
                          started_at: 2.years.ago, ended_at: 1.month.ago, status: :expired)

      get user_path
      expect(Nokogiri::HTML(response.body).at_css(".member-card__status").text.squish).to eq(I18n.t("users.space.to_renew"))
      expect(Nokogiri::HTML(response.body).css(".member-card a, .member-card button")).to be_empty
    end

    it "shows active membership and cotisation summary for a circus member" do
      circus_person = create(:person, :with_circus_membership)
      circus_user = create(:user, person: circus_person)
      login_as(circus_user)

      get user_path
      status = Nokogiri::HTML(response.body).at_css("[id^=membership-status-]").text.squish
      expect(status).to include("Adhésion Cirque", CGI.unescapeHTML(I18n.t("users.space.until", date: I18n.l(circus_person.current_membership.ended_at.to_date, format: "%d/%m/%Y"))), I18n.t("users.space.up_to_date"))
      expect(status).to include("Cotisation #{I18n.t("users.space.none")}")
      expect(response.body).not_to include(I18n.t("users.space.to_renew"))
    end

    it "says a paid contribution is paused until there is a membership that covers it" do
      circus_person = create(:person, :with_circus_membership)
      create(:contribution, person: circus_person, contribution_formula: create(:contribution_formula, :annual))
      login_as(create(:user, person: circus_person))
      card = -> { get(user_path) && Nokogiri::HTML(response.body).at_css(".member-card").text.squish }

      expect(card.call).not_to include(I18n.t("users.space.paused"))

      circus_person.current_membership.update!(started_at: 13.months.ago, ended_at: 1.month.ago)
      expect(card.call).to include(I18n.t("users.space.paused"))

      create(:membership, person: circus_person, membership_type: create(:membership_type, :basic))
      expect(card.call).to include(I18n.t("users.space.paused_category", category: MembershipCategory.training_names))
    end

    it "shows the member number as it is, and the role of a team member" do
      person_without_membership.update_columns(member_number: "25C0123") # rubocop:disable Rails/SkipsModelValidations
      user.update_columns(system_role: User.system_roles[:volunteer]) # rubocop:disable Rails/SkipsModelValidations

      get user_path

      expect(Nokogiri::HTML(response.body).at_css(".member-card").text.squish).to include("25C0123 #{user.reload.role_humanized}")
    end

    it "links privileged users to the administration area" do
      staff_person = create(:person)
      staff_user = create(:user, :admin, person: staff_person)
      login_as(staff_user)

      get user_path
      expect(Nokogiri::HTML(response.body).at_css("main header a[href='#{admin_root_path}']")).to be_present
    end

    it "does not show the administration link to standard visitors" do
      get user_path
      expect(response.body).not_to include(%(href="#{admin_root_path}"))
    end
  end

  describe "PATCH /users/:id" do
    let(:person_without_membership) { create(:person, :without_membership, phone: nil, address: nil) }
    let(:user) { create(:user, person: person_without_membership) }

    before { login_as(user) }

    it "updates postal coordinates and lands on the contact section" do
      patch user_path, params: {
        user: {
          phone: "0612345678",
          address: "1 rue du Cirque",
          zip_code: "75001",
          town: "Paris",
          country: "France"
        }
      }

      expect(response).to be_redirect
      expect(response.location).to end_with("#{user_path}#contact")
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
      patch user_path,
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
      expect(Nokogiri::HTML(response.body).at_css("[target=welcome_banner] template").inner_html).not_to include(I18n.t("users.welcome_banner.steps.coordinates"))

      get user_path
      expect(section.call(response.body, "turbo-frame")).to eq(streamed)
    end
  end

  # Only the content of the window changes: it stays open, with what was typed and the error inside.
  it "keeps the coordinates window open, with what was typed, when the save is refused" do
    create(:person, phone: "0611111111")
    user = create(:user)
    login_as(user)

    patch user_path, params: { user: { phone: "0611111111", address: "1 rue du Cirque" } },
                           headers: { "Accept" => Mime[:turbo_stream].to_s }

    stream = Nokogiri::HTML(response.body).at_css("turbo-stream")
    form = Nokogiri::HTML(stream.at_css("template").inner_html)
    expect(response).to have_http_status(:unprocessable_content)
    expect([ stream["action"], stream["target"] ]).to eq([ "update", ProfileSectionDomIds::CONTACT_FORM ])
    expect(form.at_css("[role=alert]").text).to include("Téléphone")
    expect(form.at_css("input[name='user[address]']")["value"]).to eq("1 rue du Cirque")
    expect(user.person.reload.address).not_to eq("1 rue du Cirque")
  end

  describe "DELETE /users/:id (close own account)" do
    it "closes a member's web account, keeps the member record and refuses sign-in" do
      user = create(:user)
      login_as(user)

      delete user_path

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

      delete user_path

      expect(response).to redirect_to(settings_path)
      expect(volunteer.reload).not_to be_deleted
    end
  end
end
