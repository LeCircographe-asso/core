# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::BugReports", type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  describe "GET /admin/bug_reports" do
    it "lists reports" do
      bug_report = create(:bug_report, note: "Le calendrier ne charge pas.")

      get admin_bug_reports_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(bug_report.note)
    end

    it "filters by status" do
      resolved = create(:bug_report, status: :resolved, note: "Le calendrier ne charge plus.")
      create(:bug_report, status: :new_report)

      get admin_bug_reports_path(status: "resolved")

      expect(response.body).to include(resolved.note)
    end

    it "blocks volunteers" do
      login_as(create(:user, :volunteer))

      get admin_bug_reports_path

      expect(response).to redirect_to(admin_dashboard_index_path)
    end

    it "shows the device/display badge and reporter role" do
      create(:bug_report, device_type: "mobile", display_mode: "standalone", reporter_role: "admin")

      get admin_bug_reports_path

      expect(response.body).to include(I18n.t("admin.bug_reports.device_types.mobile"))
      expect(response.body).to include(I18n.t("admin.bug_reports.display_modes.standalone"))
      expect(response.body).to include(I18n.t("admin.bug_reports.roles.admin"))
    end

    it "shows a collapsible JS error summary when present" do
      create(:bug_report, js_errors: [ { "type" => "error", "message" => "Cannot read properties of undefined" } ])

      get admin_bug_reports_path

      expect(response.body).to include("Cannot read properties of undefined")
    end

    it "calls the details of a user report JS errors" do
      create(:bug_report, js_errors: [ { "type" => "error", "message" => "boom" } ])

      get admin_bug_reports_path

      expect(response.body).to include(I18n.t("admin.bug_reports.js_errors_toggle", count: 1))
    end

    it "calls the details of an automatic report technical, and keeps the trace of a server error" do
      BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x", backtrace: [ "app/models/event.rb:11" ])

      get admin_bug_reports_path

      expect(response.body).to include(I18n.t("admin.bug_reports.technical_detail"))
      expect(response.body).not_to include(I18n.t("admin.bug_reports.js_errors_toggle", count: 1))
      expect(response.body).to include("app/models/event.rb:11")
    end

    it "hides the trace of a page not found" do
      BugReport.record_automatic!(error_class: "ActiveRecord::RecordNotFound", message: "Couldn't find it", kind: :not_found, path: "/x/3", backtrace: [ "app/models/event.rb:11" ])

      get admin_bug_reports_path

      expect(response.body).to include("find it")
      expect(response.body).not_to include("app/models/event.rb:11")
    end

    it "shows only what is left to handle by default, and everything on demand" do
      create(:bug_report, status: :new_report, note: "Nouveau souci")
      create(:bug_report, status: :in_progress, note: "Souci en cours")
      create(:bug_report, status: :resolved, note: "Souci classé")

      get admin_bug_reports_path
      expect(response.body).to include("Nouveau souci", "Souci en cours")
      expect(response.body).not_to include("Souci classé")

      get admin_bug_reports_path(status: "all")
      expect(response.body).to include("Nouveau souci", "Souci en cours", "Souci classé")
    end

    it "falls back to the open reports for an unknown filter" do
      create(:bug_report, note: "Nouveau souci")

      get admin_bug_reports_path(status: "bogus", kind: "bogus")

      expect(response).to have_http_status(:success)
      expect(response.body).to include("Nouveau souci")
    end

    it "filters by kind" do
      BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/panne")
      BugReport.record_automatic!(error_class: "ActionController::RoutingError", message: "No route matches /perdue", kind: :not_found, path: "/perdue")
      create(:bug_report, note: "Message de quelqu'un", page_url: "/accueil")

      shown = lambda do |kind|
        get admin_bug_reports_path(kind: kind)
        Nokogiri::HTML(response.body).css("li[id^=bug_report_]").map { |row| row.text[%r{/panne|/perdue|/accueil}] }
      end

      expect(shown.call("server_error")).to eq([ "/panne" ])
      expect(shown.call("not_found")).to eq([ "/perdue" ])
      expect(shown.call("user_report")).to eq([ "/accueil" ])
      expect(shown.call(nil)).to contain_exactly("/panne", "/perdue", "/accueil")
    end

    it "counts each status within the chosen kind, and each kind within the chosen status" do
      BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/panne")
      create(:bug_report)
      create(:bug_report, status: :in_progress)
      create(:bug_report, status: :resolved)

      get admin_bug_reports_path(kind: "user_report")

      labels = Nokogiri::HTML(response.body).css("main nav a, nav a").map { |link| link.text.squish }
      expect(labels).to include("À traiter 2", "Nouveau 1", "En cours 1", "Résolu 1", "Ne sera pas corrigé 0", "Tous 3")
      expect(labels).to include("Tous les types 3", "Erreurs du site 1", "Signalés par quelqu'un 2", "Pages introuvables 0")
    end

    it "shows the occurrence count for a report seen multiple times" do
      BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")

      get admin_bug_reports_path

      expect(response.body).to include("×2")
    end
  end

  describe "PATCH /admin/bug_reports/:id" do
    it "updates the status" do
      bug_report = create(:bug_report, status: :new_report)

      patch admin_bug_report_path(bug_report), params: { status: "resolved" }

      expect(bug_report.reload).to be_resolved
      expect(response).to redirect_to(admin_bug_reports_path)
    end

    # form_with url: (sans model:/scope:) rend des champs non-scopés — regression guard :
    # si ce select venait à être scopé (name="bug_report[status]"), le test ci-dessus
    # continuerait de passer (il poste `status` directement) sans jamais le détecter.
    it "renders the status select unscoped, matching what the controller reads" do
      create(:bug_report, status: :new_report)

      get admin_bug_reports_path

      expect(response.body).to match(/<select[^>]*name="status"/)
      expect(response.body).not_to include('name="bug_report[status]"')
    end

    it "goes back to the list with its filters" do
      bug_report = create(:bug_report)

      patch admin_bug_report_path(bug_report, filter_status: "new_report", filter_kind: "user_report"), params: { status: "resolved" }

      expect(response).to redirect_to(admin_bug_reports_path(status: "new_report", kind: "user_report"))
    end

    it "records who handled the ticket" do
      bug_report = create(:bug_report, status: :new_report)

      patch admin_bug_report_path(bug_report), params: { status: "in_progress" }

      expect(bug_report.reload.updated_by_user).to eq(admin)
    end

    it "shows who last handled a ticket" do
      bug_report = create(:bug_report, status: :resolved, updated_by_user: admin)

      get admin_bug_reports_path(status: "resolved")

      expect(response.body).to include(I18n.t("admin.bug_reports.handled_by", name: admin.full_name))
    end

    it "does not show a handled-by note for an untouched ticket" do
      create(:bug_report, status: :new_report, updated_by_user: nil)

      get admin_bug_reports_path

      expect(response.body).not_to include(I18n.t("admin.bug_reports.handled_by", name: ""))
    end

    it "rejects an invalid status without a 500" do
      bug_report = create(:bug_report, status: :new_report)

      patch admin_bug_report_path(bug_report), params: { status: "not_a_real_status" }

      expect(response).to redirect_to(admin_bug_reports_path)
      expect(flash[:alert]).to eq(I18n.t("admin.bug_reports.update.invalid_status"))
      expect(bug_report.reload).to be_new_report
    end
  end

  describe "PATCH /admin/bug_reports/close_not_found" do
    def not_found_report(path, **attributes)
      BugReport.record_automatic!(error_class: "ActionController::RoutingError", message: "No route matches #{path}", kind: :not_found, path: path)
               .tap { |report| report.update!(attributes) }
    end

    it "closes the new pages not found, and nothing else" do
      closed = [ not_found_report("/a"), not_found_report("/b") ]
      in_progress = not_found_report("/c", status: :in_progress)
      resolved = not_found_report("/d", status: :resolved)
      failure = BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/e")
      message = create(:bug_report)

      patch close_not_found_admin_bug_reports_path

      expect(response).to redirect_to(admin_bug_reports_path(kind: "not_found"))
      expect(flash[:notice]).to eq("2 pages introuvables classées.")
      expect(closed.map(&:reload)).to all(be_wont_fix.and(have_attributes(updated_by_user: admin)))
      expect(in_progress.reload).to be_in_progress
      expect(resolved.reload).to be_resolved
      expect([ failure.reload, message.reload ]).to all(be_new_report)
    end

    it "is refused to volunteers" do
      report = not_found_report("/a")
      login_as(create(:user, :volunteer))

      patch close_not_found_admin_bug_reports_path

      expect(response).to redirect_to(admin_dashboard_index_path)
      expect(report.reload).to be_new_report
    end

    it "is offered only on the pages not found, when there is a new one" do
      get admin_bug_reports_path(kind: "not_found")
      expect(response.body).not_to include(close_not_found_admin_bug_reports_path)

      not_found_report("/a")

      get admin_bug_reports_path(kind: "not_found")
      expect(response.body).to include(close_not_found_admin_bug_reports_path)

      [ {}, { kind: "server_error" }, { kind: "not_found", status: "resolved" } ].each do |filters|
        get admin_bug_reports_path(filters)
        expect(response.body).not_to include(close_not_found_admin_bug_reports_path)
      end
    end
  end
end
