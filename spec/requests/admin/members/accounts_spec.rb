# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Members::Accounts", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:target) { create(:user, email_address: "old@example.com") }

  describe "GET /admin/members/:member_id/account/edit" do
    it "shows the form to an admin" do
      login_as(admin)

      get edit_admin_member_account_path(target.person)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("old@example.com")
    end

    it "keeps volunteers out" do
      login_as(create(:user, :volunteer))

      get edit_admin_member_account_path(target.person)

      expect(response).to redirect_to(admin_dashboard_index_path)
    end
  end

  describe "PATCH /admin/members/:member_id/account" do
    it "lets an admin change a member's login email" do
      login_as(admin)

      patch admin_member_account_path(target.person), params: { account: { email_address: "new@example.com" } }

      expect(response).to redirect_to(admin_member_path(target.person))
      expect(target.reload.email_address).to eq("new@example.com")
    end

    it "refuses an admin on a peer's account" do
      login_as(admin)
      peer = create(:user, :admin, email_address: "peer@example.com")

      patch admin_member_account_path(peer.person), params: { account: { email_address: "mine@example.com" } }

      expect(response).to redirect_to(admin_member_path(peer.person))
      expect(peer.reload.email_address).to eq("peer@example.com")
    end

    it "re-renders the form on an invalid address" do
      login_as(admin)

      patch admin_member_account_path(target.person), params: { account: { email_address: "not-an-email" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(target.reload.email_address).to eq("old@example.com")
    end

    it "explains when the person has no web account" do
      login_as(admin)
      person = create(:person)

      patch admin_member_account_path(person), params: { account: { email_address: "new@example.com" } }

      expect(response).to redirect_to(admin_member_path(person))
      expect(flash[:alert]).to eq(I18n.t("admin.roles.no_web_account"))
    end
  end
end
