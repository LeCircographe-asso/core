# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin imports", type: :request do
  let(:admin) { create(:user, :admin) }

  before { create(:membership_type, category: :circus, price_cents: 1000, effective_until: nil) }

  it "queues the import in the background and opens its report" do
    login_as(admin)
    file = Rack::Test::UploadedFile.new(StringIO.new(import_csv(import_csv_line)), "text/csv", original_filename: "adherents.csv")

    expect { post admin_imports_path, params: { csv_file: file } }
      .to change(ImportRun, :count).by(1).and have_enqueued_job(Imports::MemberImportJob)

    run = ImportRun.last
    expect(run).to have_attributes(filename: "adherents.csv", user: admin, status: "queued")
    expect(response).to redirect_to(admin_import_run_path(run))
  end

  it "asks for a file" do
    login_as(admin)

    post admin_imports_path

    expect(flash[:alert]).to eq(I18n.t("admin.imports.create.file_required"))
  end

  it "shows the report, the history and downloads the lines to fix" do
    login_as(admin)
    run = create_import_run(import_csv(import_csv_line(email: "pas-un-email")), user: admin)
    Imports::MemberImportService.new(import_run: run).call

    get admin_imports_path
    expect(response.body).to include("adherents.csv")

    get admin_import_run_path(run)
    expect(response.body).to include("Alice Dupont", I18n.t("admin.import_runs.row_statuses.error"),
                                     I18n.t("admin.import_runs.progress.completed", count: 1),
                                     I18n.t("admin.import_runs.progress.fix_link", count: 1))

    get admin_import_run_path(run, format: :csv)
    expect(response.body).to include("Ligne,Motif", "pas-un-email")
  end

  it "shows a progress bar while the import runs" do
    login_as(admin)
    run = create_import_run(import_csv(import_csv_line), user: admin)
    run.update!(status: :running, started_at: 30.seconds.ago, total_rows: 40, processed_rows: 10)

    get admin_import_run_path(run)

    expect(response.body).to include('<progress max="40" value="10"', "25 %", I18n.t("admin.import_runs.progress.minutes_left", count: 2))
  end

  it "counts the rows already saved when an import stops" do
    login_as(admin)
    run = create_import_run(import_csv(import_csv_line), user: admin)
    run.import_rows.create!(line_number: 2, status: :error, message: "x", data: {})
    run.update!(status: :failed, error_message: "boom", total_rows: 40, processed_rows: 0)

    get admin_import_run_path(run)

    expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.import_runs.progress.stopped_at", processed: 1, total: 40)))
  end

  it "arbitrates a conflict from the report" do
    login_as(admin)
    run = create_import_run(import_csv(import_csv_line, import_csv_line(member_number: "25C002", first_name: "Léo", phone: "0611111111")), user: admin)
    Imports::MemberImportService.new(import_run: run).call
    conflict = run.import_rows.find_by!(line_number: 3)

    patch admin_import_row_path(conflict), params: { decision: "create_without_contact" }

    expect(conflict.reload).to be_created_without_contact
    expect(response).to redirect_to(admin_import_run_path(run, filter: "rejected"))
  end

  it "is refused to volunteers" do
    login_as(create(:user, :volunteer))

    get admin_imports_path

    expect(response).to redirect_to(admin_dashboard_index_path)
  end
end
