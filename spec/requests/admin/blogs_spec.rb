# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Blogs", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:blog) { create(:blog, title: "Original") }

  before { login_as(admin) }

  it "updates and deletes a post from the HTML pages" do
    patch admin_blog_path(blog), params: { blog: { title: "Changé" } }
    expect(response).to redirect_to(admin_blogs_path)
    expect(blog.reload.title).to eq("Changé")

    expect { delete admin_blog_path(blog) }.to change(Blog, :count).by(-1)
    expect(response).to redirect_to(admin_blogs_path)
  end

  it "saves a new post as a draft by default, then publishes it" do
    get new_admin_blog_path
    expect(Nokogiri::HTML(response.body).at_css("#blog_status option[selected]")["value"]).to eq("draft")

    post admin_blogs_path, params: { blog: { title: "Bientôt", content: "Texte", status: "draft" } }
    post_created = Blog.last
    expect(post_created).to be_draft
    get admin_blogs_path
    expect(response.body).to include("Bientôt", I18n.t("admin.blogs.publication.statuses.draft"))

    patch admin_blog_path(post_created), params: { blog: { status: "published" } }
    expect(post_created.reload).not_to be_draft
  end

  it "labels the form and the article in French, without stray characters" do
    blog.tags << Tag.create!(name: "Trapèze")
    get edit_admin_blog_path(blog)
    form = Nokogiri::HTML(response.body).at_css("form[action='#{admin_blog_path(blog)}']")
    expect(form.css("label").map { |label| label.text.strip }).to eq(%w[Titre Contenu Trapèze Statut])
    expect(form.at_css("input[name='blog[tag_ids][]']")["checked"]).to be_present
    expect(form.next_sibling.text.strip).to be_empty

    get admin_blog_path(blog)
    expect(response.body).to include("Titre", "Contenu")
    expect(response.body).not_to match(/Title:|Content:/)
  end

  # The JSON views were scaffold leftovers pointing at a missing partial: they are gone.
  it "serves no JSON" do
    get admin_blogs_path(format: :json)
    expect(response).to have_http_status(:not_acceptable)

    get admin_blog_path(blog, format: :json)
    expect(response).to have_http_status(:not_acceptable)
  end
end
