# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Members::Roles", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:target) { create(:user) }

  describe "PATCH /admin/members/:member_id/role" do
    it "lets an admin make a web visitor a volunteer" do
      login_as(admin)

      patch admin_member_role_path(target.person), params: { role: { system_role: "volunteer" } }

      expect(response).to redirect_to(admin_member_path(target.person))
      expect(flash[:notice]).to be_present
      expect(target.reload).to be_volunteer
    end

    it "refuses a forged promotion to admin by an admin" do
      login_as(admin)

      patch admin_member_role_path(target.person), params: { role: { system_role: "admin" } }

      expect(flash[:alert]).to eq(I18n.t("services.errors.insufficient_permissions.role_assignment"))
      expect(target.reload).to be_no_role
    end

    it "keeps volunteers out" do
      login_as(create(:user, :volunteer))

      patch admin_member_role_path(target.person), params: { role: { system_role: "volunteer" } }

      expect(response).to redirect_to(admin_dashboard_index_path)
      expect(target.reload).to be_no_role
    end

    # Decision of 2026-12-22: choosing a role on a record without an account opens the account.
    context "when the person has no web account" do
      let(:person) { create(:person, email: "future@example.com") }

      it "opens the account with the role, writes the journal and offers the form on the member page" do
        login_as(admin)

        get admin_member_path(person)
        expect(response.body).to include(I18n.t("admin.roles.account_opened.submit"))

        expect { patch admin_member_role_path(person), params: { role: { system_role: "volunteer" } } }
          .to change { JournalEntry.where(event: "user.role_changed").count }.by(1)

        user = person.reload.user
        expect(user).to have_attributes(system_role: "volunteer", email_address: "future@example.com", created_by_admin: true)
        expect(flash[:notice]).to eq(I18n.t("admin.roles.account_opened.success", name: person.full_name, email: person.email))
        expect(MailAudienceGuard.team_addresses).to include("future@example.com")
        expect(UserMailer.welcome_by_admin(user, "https://example.test/setup").to).to eq([ "future@example.com" ])
      end

      it "refuses a role the author may not give, and a record without email" do
        login_as(admin)

        patch admin_member_role_path(person), params: { role: { system_role: "admin" } }
        expect(person.reload.user).to be_nil
        expect(flash[:alert]).to eq(I18n.t("services.errors.insufficient_permissions.generic"))

        without_email = create(:person, email: nil)
        patch admin_member_role_path(without_email), params: { role: { system_role: "volunteer" } }
        expect(without_email.reload.user).to be_nil
        expect(flash[:alert]).to eq(I18n.t("admin.roles.account_opened.needs_email"))
      end

      it "lets a super admin name an admin" do
        login_as(create(:user, :super_admin))

        patch admin_member_role_path(person), params: { role: { system_role: "admin" } }

        expect(person.reload.user).to be_admin
      end
    end
  end
end
