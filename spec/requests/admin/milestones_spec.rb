# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Milestones", type: :request do
  let(:page) { Nokogiri::HTML(response.body) }

  before { login_as(create(:user, :admin)) }

  it "lists the years, most recent first, and says which one is hidden" do
    create(:milestone, year: 2023, title: "Premiers événements")
    create(:milestone, :with_photo, year: 2025, title: "Hors les murs", visible: false)

    get admin_milestones_path

    expect(response).to have_http_status(:success)
    expect(page.text.index("Hors les murs")).to be < page.text.index("Premiers événements")
    expect(page.text.scan(I18n.t("admin.milestones.index.hidden")).size).to eq(1)
  end

  it "is reached from the site pages hub" do
    get admin_hubs_pages_path

    expect(page.at_css(%(a[href="#{admin_milestones_path}"]))).to be_present
  end

  it "creates a year with its photo" do
    photo = Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/small/hero_01.webp"), "image/webp")

    post admin_milestones_path, params: { milestone: { year: 2028, title: "Nouveau lieu", body: "Texte", visible: "1", photo: } }

    expect(response).to redirect_to(admin_milestones_path)
    expect(Milestone.find_by(year: 2028).photo).to be_attached
  end

  it "shows the form again for a year already taken, even with a photo" do
    create(:milestone, year: 2028)
    photo = Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/small/hero_01.webp"), "image/webp")

    expect { post admin_milestones_path, params: { milestone: { year: 2028, title: "Doublon", photo: } } }
      .not_to change(Milestone, :count)

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "offers to remove the photo only when there is one" do
    get edit_admin_milestone_path(create(:milestone, :with_photo))
    expect(page.at_css("input[type=checkbox][name='milestone[remove_photo]']")).to be_present

    get edit_admin_milestone_path(create(:milestone))
    expect(Nokogiri::HTML(response.body).at_css("input[name='milestone[remove_photo]']")).to be_nil
  end

  it "updates and deletes a year" do
    milestone = create(:milestone)

    patch admin_milestone_path(milestone), params: { milestone: { title: "Titre corrigé", visible: "0" } }
    expect(milestone.reload).to have_attributes(title: "Titre corrigé", visible: false)

    expect { delete admin_milestone_path(milestone) }.to change(Milestone, :count).by(-1)
    expect(response).to redirect_to(admin_milestones_path)
  end

  it "is closed to volunteers" do
    milestone = create(:milestone)
    login_as(create(:user, :volunteer))

    get admin_milestones_path
    expect(response).to redirect_to(admin_dashboard_index_path)
    expect { delete admin_milestone_path(milestone) }.not_to change(Milestone, :count)
    expect { post admin_milestones_path, params: { milestone: { year: 2030, title: "Non" } } }.not_to change(Milestone, :count)
  end
end
