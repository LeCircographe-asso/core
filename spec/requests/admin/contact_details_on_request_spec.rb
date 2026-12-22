# frozen_string_literal: true

require "rails_helper"

# Decision of 2026-12-23: a volunteer sees a member's contact details on request only, and the
# request is written to the journal. Admins see everything, as before.
RSpec.describe "Member contact details on request", type: :request do
  let(:person) do
    create(:person, first_name: "Ondine", last_name: "Trapeze", email: "ondine.trapeze@example.test",
                    phone: "0611223344", birth_date: Date.new(1990, 4, 12))
  end

  before { person }

  context "as a volunteer" do
    before { login_as(create(:user, :volunteer)) }

    it "lists members without their email or phone, and still finds one by email" do
      create(:person, first_name: "Basile", last_name: "Monocycle", email: "basile@example.test")
      get admin_members_path(search: "ondine.trapeze@example.test")

      expect(response.body).to include("Trapeze")
      expect(response.body).not_to include("Monocycle")
      expect(response.body).not_to include("0611223344")
      expect(CGI.unescapeHTML(response.body).scan("ondine.trapeze@example.test").size).to eq(2) # the search field and its hidden twin only
    end

    it "hides the details on the member page until asked, then shows them once and journals the click" do
      get admin_member_path(person)
      expect(response.body).not_to include("ondine.trapeze@example.test", "0611223344", "12/04/1990")
      expect(response.body).to include(I18n.t("admin.members.member_info.reveal_contact"))

      expect { post admin_member_contact_reveal_path(person) }
        .to change { JournalEntry.where(event: "member.contact_revealed", person: person).count }.by(1)
      follow_redirect!
      expect(response.body).to include("ondine.trapeze@example.test", "0611223344", "12/04/1990")

      get admin_member_path(person)
      expect(response.body).not_to include("0611223344")
    end
  end

  it "shows everything to an admin, without a button" do
    login_as(create(:user, :admin))

    get admin_member_path(person)
    expect(response.body).to include("ondine.trapeze@example.test", "0611223344")
    expect(response.body).not_to include(I18n.t("admin.members.member_info.reveal_contact"))

    get admin_members_path(search: "Trapeze")
    expect(response.body).to include("0611223344").or include("06 11 22 33 44")
  end
end
