# frozen_string_literal: true

require "rails_helper"

RSpec.describe UserManagement::RoleChanger do
  let(:super_admin) { create(:user, :super_admin) }
  let(:admin) { create(:user, :admin) }
  let(:no_role) { create(:user) }

  def change(user, role, by:)
    described_class.new(user_id: user.id, system_role: role, changed_by_id: by.id).call
  end

  it "lets an admin promote a web visitor to volunteer, and take the role back" do
    expect(change(no_role, "volunteer", by: admin)).to be_success
    expect(no_role.reload).to be_volunteer

    expect(change(no_role, "no_role", by: admin)).to be_success
    expect(no_role.reload).to be_no_role
  end

  it "lets a super_admin promote someone to admin and demote them" do
    expect(change(no_role, "admin", by: super_admin)).to be_success
    expect(no_role.reload).to be_admin

    expect(change(no_role, "volunteer", by: super_admin)).to be_success
    expect(no_role.reload).to be_volunteer
  end

  it "refuses a role the editor cannot assign" do
    result = change(no_role, "admin", by: admin)

    expect(result).not_to be_success
    expect(result.message).to eq(I18n.t("services.errors.insufficient_permissions.role_assignment"))
    expect(no_role.reload).to be_no_role
  end

  it "never assigns super_admin, even for a super_admin" do
    expect(change(no_role, "super_admin", by: super_admin)).not_to be_success
    expect(no_role.reload).to be_no_role
  end

  it "refuses to touch an account of equal or higher rank" do
    other_admin = create(:user, :admin)

    expect(change(other_admin, "volunteer", by: admin).message)
      .to eq(I18n.t("services.errors.insufficient_permissions.role_change"))
    expect(change(super_admin, "admin", by: admin)).not_to be_success
    expect(other_admin.reload).to be_admin
    expect(super_admin.reload).to be_super_admin
  end

  it "refuses to change your own role" do
    expect(change(super_admin, "admin", by: super_admin)).not_to be_success
    expect(super_admin.reload).to be_super_admin
  end

  it "refuses an unknown role" do
    expect(change(no_role, "owner", by: super_admin)).not_to be_success
  end

  it "instruments the change for audit" do
    events = []
    callback = ->(*args) { events << ActiveSupport::Notifications::Event.new(*args).payload }

    ActiveSupport::Notifications.subscribed(callback, "user.role_changed") do
      change(no_role, "volunteer", by: admin)
    end

    expect(events).to contain_exactly(
      hash_including(user_id: no_role.id, changed_by_id: admin.id, from: "no_role", to: "volunteer")
    )
  end
end
