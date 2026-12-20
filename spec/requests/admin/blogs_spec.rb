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
    expect(form.css("label").map { |label| label.text.strip }).to eq([ "Titre", "Contenu", "Image de couverture", "Trapèze", "Statut" ])
    expect(form.at_css("input[name='blog[tag_ids][]']")["checked"]).to be_present
    expect(form.parent.xpath("text()").text.strip).to be_empty

    get admin_blog_path(blog)
    article = Nokogiri::HTML(response.body)
    expect(article.at_css("h1").text.strip).to eq(blog.title)
    expect(article.at_css("article").text.squish).to include("Trapèze", blog.content.to_plain_text)
    expect(response.body).not_to match(/Title:|Content:/)
  end

  it "deletes a post that has tags" do
    blog.tags << Tag.create!(name: "Trapèze")

    expect { delete admin_blog_path(blog) }.to change(Blog, :count).by(-1)
    expect(response).to redirect_to(admin_blogs_path)
  end

  describe "cover image" do
    let(:image) { Rack::Test::UploadedFile.new(Rails.root.join("app/assets/images/lelieu1.webp"), "image/webp") }
    let(:text_file) { Rack::Test::UploadedFile.new(StringIO.new("texte"), "text/plain", original_filename: "notes.txt") }

    it "is uploaded from the form, then shown on the article and in the list" do
      post admin_blogs_path, params: { blog: { title: "Avec photo", status: "published", cover_image: image } }
      article = Blog.last
      expect(article.cover_image).to be_attached

      [ blog_path(article), newsletter_blogs_path, edit_admin_blog_path(article) ].each do |path|
        get path
        expect(Nokogiri::HTML(response.body).css("img[src*='/rails/active_storage/']").size).to eq(1), path
      end
    end

    it "keeps the current cover when the form is saved without a new file" do
      blog.cover_image.attach(image)
      patch admin_blog_path(blog), params: { blog: { title: "Changé" } }

      expect(blog.reload.cover_image).to be_attached
    end

    it "refuses a file that is not an image and changes nothing" do
      tag = Tag.create!(name: "Trapèze")
      blog.tags << tag
      patch admin_blog_path(blog), params: { blog: { title: "Changé", cover_image: text_file } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(Nokogiri::HTML(response.body).at_css("#main-content [role=alert]").text).to include("Image de couverture doit être une image")
      expect(blog.reload).to have_attributes(title: "Original", tags: [ tag ])
      expect(blog.cover_image).not_to be_attached

      post admin_blogs_path, params: { blog: { title: "Nouveau", cover_image: text_file } }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  # The JSON views were scaffold leftovers pointing at a missing partial: they are gone.
  it "serves no JSON" do
    get admin_blogs_path(format: :json)
    expect(response).to have_http_status(:not_acceptable)

    get admin_blog_path(blog, format: :json)
    expect(response).to have_http_status(:not_acceptable)
  end
end
