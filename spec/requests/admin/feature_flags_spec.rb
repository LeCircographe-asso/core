# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::FeatureFlags", type: :request do
  let(:super_admin) { create(:user, :super_admin) }

  def switch_state(key)
    Nokogiri::HTML(response.body).at_css("#feature_flag_#{key} [role=switch]")&.[]("aria-checked")
  end

  it "shows every flag, with a switch only for those that can be flipped from the page" do
    login_as(super_admin)

    get admin_feature_flags_path

    expect(response).to have_http_status(:success)
    expect(response.body).not_to include("translation_missing", "Translation missing")
    FeatureFlag.all.each { |flag| expect(response.body).to include("feature_flag_#{flag.key}") }
    expect(switch_state(:public_registration)).to eq("true")
    expect(switch_state(:bug_report_widget)).to eq("false")
    expect(switch_state(:mailer_deliveries)).to be_nil
  end

  it "closes public sign-up at once and logs who did it" do
    login_as(super_admin)

    patch admin_feature_flag_path(:public_registration), params: { enabled: "false" }

    expect(response).to redirect_to(admin_feature_flags_path)
    expect(FeatureFlagChange.last).to have_attributes(flag: "public_registration", enabled: false, changed_by_user: super_admin)
    follow_redirect!
    expect(switch_state(:public_registration)).to eq("false")
    expect(response.body).to include(CGI.escapeHTML(super_admin.person.full_name))

    delete session_path
    get new_registration_path
    expect(response).to redirect_to(root_path)
  end

  it "opens the room request form for visitors" do
    login_as(super_admin)
    patch admin_feature_flag_path(:room_booking), params: { enabled: "true" }

    get contact_path

    expect(response.body).to include("room_booking[project_name]")
  end

  it "shows the bug report button once it is on" do
    login_as(super_admin)
    get root_path
    expect(response.body).not_to include('data-controller="bug-report"')

    patch admin_feature_flag_path(:bug_report_widget), params: { enabled: "true" }

    get root_path
    expect(response.body).to include('data-controller="bug-report"')
  end

  it "hides the blog from the website while articles can still be prepared in the admin" do
    blog = create(:blog)
    login_as(super_admin)
    get page_path("news")
    expect(response.body).to include("news-tab-actus", "news-panel-actus")

    patch admin_feature_flag_path(:blog), params: { enabled: "false" }

    get page_path("news")
    expect(response).to have_http_status(:success)
    expect(response.body).not_to include("news-tab-actus", "news-panel-actus", "accordion-actualites-body", "translation_missing")
    expect(response.body).to include("news-panel-avenir")
    [ blog_path(blog), newsletter_blogs_path, latest_blogs_path ].each do |path|
      get path
      expect(response).to have_http_status(:not_found)
    end
    notice = CGI.escapeHTML(I18n.t("admin.blogs.disabled"))
    [ admin_blogs_path, new_admin_blog_path, edit_admin_blog_path(blog), admin_blog_path(blog) ].each do |path|
      get path
      expect(response.body).to include(notice)
    end
    expect { post admin_blogs_path, params: { blog: { title: "Brouillon", content: "Bientôt", status: "published" } } }.to change(Blog, :count).by(1)

    patch admin_feature_flag_path(:blog), params: { enabled: "true" }
    get blog_path(Blog.last)
    expect(response).to have_http_status(:success)
    get admin_blogs_path
    expect(response.body).not_to include(notice)
  end

  it "logs nothing when the switch is already in that state" do
    login_as(super_admin)

    expect { patch admin_feature_flag_path(:room_booking), params: { enabled: "false" } }
      .not_to change(FeatureFlagChange, :count)
  end

  it "cannot change a flag set on the server" do
    login_as(super_admin)

    expect { patch admin_feature_flag_path(:mailer_deliveries), params: { enabled: "false" } }
      .not_to change(FeatureFlagChange, :count)
    expect(response).to have_http_status(:not_found)
  end

  it "is refused to admins" do
    login_as(create(:user, :admin))

    get admin_feature_flags_path
    expect(response).to redirect_to(admin_dashboard_index_path)

    expect { patch admin_feature_flag_path(:room_booking), params: { enabled: "true" } }
      .not_to change(FeatureFlagChange, :count)
    expect(response).to redirect_to(admin_dashboard_index_path)
  end
end
