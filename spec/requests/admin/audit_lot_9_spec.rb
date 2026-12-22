# frozen_string_literal: true

require "rails_helper"

# Decisions of 2026-12-22 on the audit (issue #895), one example or two each.
RSpec.describe "Audit fixes, lot 9", type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  describe "a closed register" do
    let(:person) { create(:person, :with_circus_membership) }
    let(:list) { create(:attendance_list, status: :close) }

    it "takes no check-in, and says why" do
      result = Attendances::Creator.new(person_id: person.id, attendance_list_id: list.id).call

      expect(result).not_to be_success
      expect(result.message).to eq(I18n.t("services.errors.attendance_list_not_open", name: list.name))
      expect(list.attendances).to be_empty
    end

    it "takes check-ins again once reopened" do
      list.update!(status: :open)

      expect(Attendances::Creator.new(person_id: person.id, attendance_list_id: list.id).call).to be_success
    end
  end
end
