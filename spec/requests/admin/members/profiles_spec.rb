# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Members::Profiles", type: :request do
  let(:person) { create(:person, reduced_rate_eligible: true, reduced_rate_reason: "Étudiant") }

  before { login_as(create(:user, :admin)) }

  it "opens the form with the known reason, so that saving does not lose it" do
    get edit_admin_member_profile_path(person)

    selected = Nokogiri::HTML(response.body).css("select[name='person[reduced_rate_reason]'] option[selected]")
    expect(selected.pluck("value")).to eq([ "Étudiant" ])
  end

  it "names the missing reason in French" do
    patch admin_member_profile_path(person), params: { person: { reduced_rate_eligible: "1", reduced_rate_reason: "" } }

    expect(CGI.unescapeHTML(response.body)).to include("Motif du tarif réduit doit être renseigné")
  end
end
