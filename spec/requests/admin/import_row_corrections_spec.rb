# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::ImportRows::Corrections", type: :request do
  let!(:admin) { create(:user, :admin) }
  let!(:membership_type) { create(:membership_type, category: :circus, price_cents: 1000, effective_until: nil) }
  let(:run) do
    run = create_import_run(import_csv(import_csv_line(email: "32 rue Brasseur 59000 lille"), import_csv_line(member_number: "25C002", first_name: "Léo",
                                                                                                           email: "leo@example.test", phone: "0611111111", payment_date: "26/04/1988")), user: admin)
    Imports::MemberImportService.new(import_run: run).call
    run
  end
  let(:bad_email) { run.import_rows.find_by!(line_number: 2) }
  let(:bad_date) { run.import_rows.find_by!(line_number: 3) }

  before { login_as(admin) }

  it "shows the row's data in a form" do
    get edit_admin_import_row_correction_path(bad_email)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("32 rue Brasseur 59000 lille", "Enregistrer et réimporter")
  end

  it "imports the corrected row, dated by its payment, and records who fixed it" do
    patch admin_import_row_correction_path(bad_date), params: { correction: { payment_date: "26/04/2025" } }

    expect(response).to redirect_to(admin_import_run_path(run, filter: "rejected"))
    bad_date.reload
    expect(bad_date).to have_attributes(status: "created", resolved_by_user: admin)
    expect(bad_date.data["payment_date"]).to eq("26/04/2025")
    expect(bad_date.person.memberships.sole.created_at.to_date).to eq(Date.new(2025, 4, 26))
    expect(JournalEntry.find_by(event: "import.row_corrected")).to have_attributes(actor: admin, data: include("line" => 3, "status" => "created"))
  end

  it "keeps the row to fix, with the new message, when the problem remains" do
    patch admin_import_row_correction_path(bad_email), params: { correction: { email: "toujours pas un email" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Toujours à traiter")
    expect(bad_email.reload).to be_error
    expect(Person.where(last_name: "Dupont")).to be_empty
  end

  it "refuses a row that is already imported" do
    patch admin_import_row_correction_path(bad_date), params: { correction: { payment_date: "26/04/2025" } }
    get edit_admin_import_row_correction_path(bad_date)

    expect(response).to redirect_to(admin_import_run_path(run))
  end

  it "is closed to volunteers" do
    login_as(create(:user, :volunteer))

    get edit_admin_import_row_correction_path(bad_email)

    expect(response).not_to have_http_status(:ok)
  end
end
