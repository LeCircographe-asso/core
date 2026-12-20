# frozen_string_literal: true

require "rails_helper"

# Les gestionnaires de mots de passe (LastPass…) ne posent pas leur icône dans les champs de l'admin.
RSpec.describe "Admin fields and password managers", type: :request do
  let(:typed_fields) do
    skipped = %w[hidden checkbox radio submit file].map { |type| ":not([type='#{type}'])" }.join
    "input:not([readonly])#{skipped}, textarea"
  end

  def fields
    Nokogiri::HTML5(response.body).css(typed_fields)
  end

  def ignored?(field)
    field["data-lpignore"] == "true" && field["data-1p-ignore"] == "true" && field["data-form-type"] == "other"
  end

  context "when signed in as an admin" do
    let(:person) { create(:person) }

    before { login_as(create(:user, :admin)) }

    {
      "new member" => -> { new_admin_member_path },
      "member profile" => -> { edit_admin_member_profile_path(person) },
      "members list" => -> { admin_members_path },
      "front desk" => -> { admin_front_desk_path },
      "new person at the front desk" => -> { new_admin_front_desk_person_path },
      "opening hours" => -> { edit_admin_opening_hours_path }
    }.each do |page, path|
      it "marks every field of the #{page} page" do
        get instance_exec(&path)

        expect(response).to have_http_status(:ok)
        marked, unmarked = fields.partition { |field| ignored?(field) }
        expect(marked).not_to be_empty
        expect(unmarked.map(&:to_html)).to be_empty
      end
    end

    it "marks every field of the new room booking page", :room_booking_enabled do
      get new_admin_room_booking_path

      expect(fields).not_to be_empty
      expect(fields.reject { |field| ignored?(field) }.map(&:to_html)).to be_empty
    end

    it "keeps the field's own data attributes" do
      get new_admin_member_path

      birth_date = fields.find { |field| field["name"].to_s.end_with?("[birth_date]") }
      expect(birth_date["data-minor-calculator-target"]).to eq("birthDate")
    end
  end

  it "leaves the sign-in form to the password manager" do
    get new_session_path

    expect(fields.pluck("type")).to include("password")
    expect(fields.select { |field| ignored?(field) }).to be_empty
  end
end
