# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::JournalEntries", type: :request do
  let(:person) { create(:person, first_name: "Lina", last_name: "Journal") }

  before do
    JournalEntry.create!(event: "payment.cancelled", audience: "admin", person: person, data: { "payment_id" => 7 })
    JournalEntry.create!(event: "user.role_changed", audience: "super_admin", data: { "from" => "volunteer", "to" => "admin" })
  end

  it "shows admins the day-to-day actions only" do
    login_as(create(:user, :admin))

    get admin_journal_entries_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Paiement annulé", "Lina")
    expect(response.body).not_to include("Rôle changé")
  end

  it "shows super admins every action, and filters by action type" do
    login_as(create(:user, :super_admin))

    get admin_journal_entries_path
    expect(response.body).to include("Paiement annulé", "Rôle changé")

    get admin_journal_entries_path(event: "user.role_changed")
    expect(response.body).to include("Avant : volunteer")
    expect(response.body).not_to include("N° de paiement : 7")
  end

  it "ignores a filter on an action the user may not see" do
    login_as(create(:user, :admin))

    get admin_journal_entries_path(event: "user.role_changed")

    expect(response.body).to include("Paiement annulé")
    expect(response.body).not_to include("Avant : volunteer")
  end

  it "is closed to volunteers" do
    login_as(create(:user, :volunteer))

    get admin_journal_entries_path

    expect(response).not_to have_http_status(:ok)
    expect(response.body).not_to include("Paiement annulé")
  end
end
