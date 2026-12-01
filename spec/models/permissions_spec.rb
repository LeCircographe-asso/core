# frozen_string_literal: true

require "rails_helper"

# Executable version of the matrix in docs/domain/role_permissions.md.
RSpec.describe Permissions do
  front_desk = %w[
    admin_zone.access members.create members.edit_profile
    sales.record attendances.manage events.manage notepad.write exceptional_closures.manage
  ]
  admin_only = %w[
    members.archive accounts.create accounts.manage roles.assign
    payments.correct items.offer member_numbers.edit pricing.manage
    site_pages.manage blog.manage gallery.manage board_members.manage partners.manage opening_hours.manage
    exports.run imports.run duplicates.merge bug_reports.review data_health.review donation_receipts.issue
  ]
  super_admin_only = %w[members.restore bug_report_widget.configure feature_flags.manage].freeze

  {
    "super_admin" => front_desk + admin_only + super_admin_only,
    "admin" => front_desk + admin_only,
    "volunteer" => front_desk,
    "web_visitor" => []
  }.each do |role, expected|
    it "grants #{role} exactly its bundle" do
      granted = described_class::ALL.select { |permission| described_class.granted?(role, permission) }

      expect(granted).to match_array(expected)
    end
  end

  it "refuses everything to an unknown or missing role" do
    expect(described_class::ALL.none? { |permission| described_class.granted?(nil, permission) }).to be(true)
  end

  it "raises on an unknown permission instead of answering" do
    expect { described_class.granted?("admin", "blog.manag") }.to raise_error(ArgumentError)
  end

  it "keeps the legacy Roleable shortcuts in line with the catalogue" do
    shortcuts = {
      can_manage_users?: "accounts.manage", can_manage_payments?: "sales.record", can_offer_items?: "items.offer",
      can_edit_member_numbers?: "member_numbers.edit", can_manage_attendance_lists?: "attendances.manage",
      can_manage_events?: "events.manage", can_manage_blogs?: "blog.manage", can_manage_gallery?: "gallery.manage",
      can_manage_board_members?: "board_members.manage", can_manage_partners?: "partners.manage",
      can_manage_opening_hours?: "opening_hours.manage", can_manage_notepad?: "notepad.write",
      can_access_admin_zone?: "admin_zone.access"
    }

    User.system_roles.each_key do |role|
      user = User.new(system_role: role)
      shortcuts.each { |method, permission| expect(user.public_send(method)).to eq(user.can?(permission)), "#{role} #{method}" }
    end
  end

  it "rejects an unknown permission when a controller declares it" do
    expect { Class.new(Admin::BaseController) { require_permission "blog.manag" } }.to raise_error(ArgumentError)
  end
end
