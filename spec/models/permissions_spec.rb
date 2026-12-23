# frozen_string_literal: true

require "rails_helper"

# Executable version of the matrix in docs/domain/role_permissions.md.
RSpec.describe Permissions do
  front_desk = %w[
    admin_zone.access members.create members.edit_profile accounts.invite
    sales.record memberships.offer attendances.manage events.manage notepad.write
  ]
  admin_only = %w[
    members.read_contact members.archive accounts.manage roles.assign contact_messages.manage room_bookings.manage
    attendance_lists.delete payments.correct memberships.correct items.offer member_numbers.edit pricing.manage
    site_pages.manage blog.manage gallery.manage board_members.manage partners.manage milestones.manage
    opening_hours.manage exceptional_closures.manage
    exports.run imports.run duplicates.merge bug_reports.review donation_receipts.issue journal.read
  ]
  super_admin_only = %w[stored_data.delete members.restore feature_flags.manage data_health.review audience.read sumup_trial.run].freeze

  {
    "super_admin" => front_desk + admin_only + super_admin_only,
    "admin" => front_desk + admin_only,
    "volunteer" => front_desk,
    "no_role" => []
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

  it "keeps User#can_access_admin_zone? in line with the catalogue" do
    User.system_roles.each_key do |role|
      user = User.new(system_role: role)
      expect(user.can_access_admin_zone?).to eq(user.can?("admin_zone.access")), role
    end
  end

  it "rejects an unknown permission when a controller declares it" do
    expect { Class.new(Admin::BaseController) { require_permission "blog.manag" } }.to raise_error(ArgumentError)
  end
end
