# frozen_string_literal: true

require "rails_helper"

# Decision of 2026-12-22: after signing in, a person comes back to the page they were on.
RSpec.describe "Page a sign-in comes back to", type: :request do
  let(:member) { create(:user) }

  def sign_in_from(referer)
    get new_session_path, headers: { "HTTP_REFERER" => referer }
    post session_path, params: { email_address: member.email_address, password: member.password }
  end

  it "comes back to the page of the site where « Se connecter » was clicked" do
    sign_in_from("http://www.example.com/events/upcoming?page=2")

    expect(response).to redirect_to("/events/upcoming?page=2")
  end

  it "goes to the member's own space from the home page, an account page or another site" do
    [ "http://www.example.com/", "http://www.example.com/passwords/new", "https://ailleurs.example/piege" ].each do |referer|
      sign_in_from(referer)
      expect(response).to redirect_to(user_path), "from #{referer}"
      reset!
    end
  end
end
