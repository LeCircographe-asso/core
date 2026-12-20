# frozen_string_literal: true

require "rails_helper"

# First steps banner in the member space (L7).
RSpec.describe "Welcome banner", type: :request do
  let(:user) { create(:user, person: create(:person, :without_membership, first_name: "Ada", phone: nil)) }
  let(:title) { I18n.t("users.welcome_banner.title") }

  before { login_as(user) }

  it "lists the missing first steps" do
    get user_path

    expect(response.body).to include(title, I18n.t("users.welcome_banner.steps.membership"))
  end

  it "stays hidden once dismissed" do
    delete welcome_banner_path

    expect(user.reload.welcome_dismissed_at).to be_present
    get user_path
    expect(response.body).not_to include(title)
  end

  it "disappears once its membership link has been followed, whatever is left to do" do
    get user_path
    form = Nokogiri::HTML(response.body).at_css("#welcome_banner input[name=step][value=membership]").ancestors("form").first
    expect(form["action"]).to eq(welcome_banner_path)

    delete welcome_banner_path, params: { step: "membership" }

    expect(response).to redirect_to(adhesion_path)
    get user_path
    expect(response.body).not_to include(title)
  end

  it "stays when the membership page is opened another way" do
    get adhesion_path
    get user_path

    expect(response.body).to include(title)
  end

  it "disappears when every step is done" do
    user.person.update!(phone: "0611223344", address: "1 rue du Cirque")
    create(:membership, person: user.person)

    get user_path

    expect(response.body).not_to include(title)
  end
end
