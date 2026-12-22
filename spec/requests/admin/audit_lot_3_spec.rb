# frozen_string_literal: true

require "rails_helper"

# Small fixes from the audit of 2026-12-21 (issue #895), one example each.
RSpec.describe "Audit fixes, lot 3", type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  it "lets an expired membership still marked active stop blocking the deletion" do
    person = create(:person, :without_membership)
    create(:membership, person:, status: :active, started_at: 2.years.ago, ended_at: 1.year.ago)

    expect(person).not_to have_financial_data
  end

  it "does not show a closed web account as active" do
    user = create(:user)
    user.update!(deleted_at: Time.current)

    html = ApplicationController.render(WebAccountIconComponent.new(person: user.person), layout: false)

    expect(html).to include(I18n.t("admin.members.web_account_icon.closed"), "text-red-500")
  end

  it "saves the occupation and the specialty from the member form" do
    person = create(:person)

    patch admin_member_profile_path(person), params: { person: { occupation: "Menuisière", specialty: "Trapèze" } }

    expect(person.reload).to have_attributes(occupation: "Menuisière", specialty: "Trapèze")
  end

  it "creates an attendance list without a name: the site picks one" do
    expect do
      post admin_attendance_lists_path, params: { attendance_list: { name: "", list_type: "training", start_date: Date.current } }
    end.to change(AttendanceList, :count).by(1)

    expect(AttendanceList.last.name).to be_present
  end

  it "lists in a member's payment history what was paid for them by someone else" do
    payer, beneficiary = create(:person), create(:person)
    payment = create(:payment, person: payer, status: :success)
    create(:payment_line, payment:, person: beneficiary, item_type: "Donation", item_id: payment.id, amount_cents: 500, description: "Don")

    get admin_payments_path(person_id: beneficiary.id, period: "all")

    expect(response.body).to include("payment_row_#{payment.id}")
  end
end
