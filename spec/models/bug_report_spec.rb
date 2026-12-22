# frozen_string_literal: true

require "rails_helper"

RSpec.describe BugReport, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  let(:image_path) { Rails.root.join("app/assets/images/lelieu1.webp") }

  it "is invalid without a note" do
    bug_report = BugReport.new
    expect(bug_report).not_to be_valid
    expect(bug_report.errors[:note]).to be_present
  end

  it "is valid with a note only, person and screenshot optional" do
    bug_report = BugReport.new(note: "Erreur 500 sur la fiche membre.")
    expect(bug_report).to be_valid
  end

  it "defaults to status new_report" do
    bug_report = create(:bug_report)
    expect(bug_report).to be_new_report
  end

  it "can be linked to a person or left anonymous" do
    with_person = create(:bug_report, :with_person)
    anonymous = create(:bug_report, person: nil)

    expect(with_person.person).to be_present
    expect(anonymous.person).to be_nil
  end

  it "rejects a non-image screenshot content type" do
    bug_report = BugReport.new(note: "Erreur 500 sur la fiche membre.")
    bug_report.screenshot.attach(io: File.open(image_path), filename: "notes.txt", content_type: "text/plain", identify: false)

    expect(bug_report).not_to be_valid
    expect(bug_report.errors[:screenshot]).to be_present
  end

  it "orders by most recent first" do
    older = create(:bug_report, created_at: 2.days.ago)
    newer = create(:bug_report, created_at: 1.day.ago)

    expect(BugReport.ordered).to eq([ newer, older ])
  end

  it "puts an old error that came back before a newer report" do
    came_back = create(:bug_report, created_at: 5.days.ago, last_occurred_at: 1.hour.ago)
    newer = create(:bug_report, created_at: 1.day.ago)

    expect(BugReport.ordered).to eq([ came_back, newer ])
  end

  it "gives every report one kind, the same as the filter" do
    reports = {
      "user_report" => create(:bug_report),
      "not_found" => BugReport.record_automatic!(error_class: "ActiveRecord::RecordNotFound", message: "x", kind: :not_found, path: "/a"),
      "server_error" => BugReport.record_automatic!(error_class: "StandardError", message: "x", kind: :error, path: "/b")
    }
    without_details = create(:bug_report, source: :automatic, js_errors: [])

    reports.each { |kind, report| expect(report.kind).to eq(kind) }
    expect(without_details.kind).to eq("server_error")
    expect(BugReport::KINDS.index_with { |kind| BugReport.of_kind(kind).ids.sort }).to eq(
      "user_report" => [ reports["user_report"].id ],
      "not_found" => [ reports["not_found"].id ],
      "server_error" => [ reports["server_error"].id, without_details.id ].sort
    )
  end

  describe "device/display context" do
    it "accepts a known device_type and display_mode" do
      bug_report = build(:bug_report, device_type: "mobile", display_mode: "standalone")
      expect(bug_report).to be_valid
    end

    it "leaves device_type and display_mode nil when not provided" do
      bug_report = build(:bug_report)
      expect(bug_report.device_type).to be_nil
      expect(bug_report.display_mode).to be_nil
    end

    it "rejects an unknown device_type instead of raising" do
      bug_report = build(:bug_report, device_type: "smart_fridge")
      expect(bug_report).not_to be_valid
      expect(bug_report.errors[:device_type]).to be_present
    end

    it "rejects an unknown reporter_role" do
      bug_report = build(:bug_report, reporter_role: "dictator")
      expect(bug_report).not_to be_valid
      expect(bug_report.errors[:reporter_role]).to be_present
    end

    it "stores js_errors as an array of hashes" do
      bug_report = create(:bug_report, js_errors: [ { "type" => "error", "message" => "boom" } ])
      expect(bug_report.reload.js_errors).to eq([ { "type" => "error", "message" => "boom" } ])
    end

    it "defaults js_errors to an empty array" do
      expect(create(:bug_report).js_errors).to eq([])
    end
  end

  describe ".record_automatic!" do
    it "creates an automatic report on the first occurrence" do
      report = BugReport.record_automatic!(
        error_class: "ActiveRecord::RecordNotFound",
        message: "Couldn't find Event with 'id'=999",
        kind: :error,
        path: "/events/999",
        backtrace: [ "app/controllers/events_controller.rb:11" ]
      )

      expect(report).to be_automatic
      expect(report.occurrence_count).to eq(1)
      expect(report.note).to eq("Erreur serveur (ActiveRecord::RecordNotFound) : /events/999")
      expect(report.js_errors.first["type"]).to eq("server_error")
      expect(report.js_errors.first["stack"]).to include("events_controller.rb")
    end

    it "labels a routing miss distinctly from a server error" do
      report = BugReport.record_automatic!(error_class: "ActionController::RoutingError", message: "No route matches /bogus", kind: :not_found, path: "/bogus")

      expect(report.note).to eq("Page introuvable (404) : /bogus")
    end

    it "labels a failed job with its job class" do
      report = BugReport.record_automatic!(error_class: "Net::ReadTimeout", message: "timeout", kind: :job_error, path: "job:ActionMailer::MailDeliveryJob")

      expect(report.note).to eq("Erreur de job (Net::ReadTimeout) : ActionMailer::MailDeliveryJob")
      expect(report.js_errors.first["type"]).to eq("server_job_error")
    end

    it "increments occurrence_count instead of duplicating within the dedup window" do
      first = BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      second = BugReport.record_automatic!(error_class: "StandardError", message: "boom (again)", kind: :error, path: "/x")

      expect(second.id).to eq(first.id)
      expect(second.occurrence_count).to eq(2)
      expect(BugReport.count).to eq(1)
    end

    it "groups occurrences across different record ids at the same route" do
      BugReport.record_automatic!(error_class: "ActiveRecord::RecordNotFound", message: "boom", kind: :error, path: "/events/111")
      report = BugReport.record_automatic!(error_class: "ActiveRecord::RecordNotFound", message: "boom", kind: :error, path: "/events/222")

      expect(BugReport.count).to eq(1)
      expect(report.occurrence_count).to eq(2)
    end

    it "starts a new report once the dedup window has passed" do
      travel_to 20.minutes.ago do
        BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      end

      BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")

      expect(BugReport.count).to eq(2)
    end

    it "reopens a report marked resolved when the same error recurs" do
      first = BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      first.update!(status: :resolved)

      recurred = BugReport.record_automatic!(error_class: "StandardError", message: "boom (again)", kind: :error, path: "/x")

      expect(recurred.id).to eq(first.id)
      expect(recurred).to be_new_report
      expect(recurred.occurrence_count).to eq(2)
    end

    it "reopens a report marked wont_fix when the same error recurs" do
      first = BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      first.update!(status: :wont_fix)

      recurred = BugReport.record_automatic!(error_class: "StandardError", message: "boom (again)", kind: :error, path: "/x")

      expect(recurred).to be_new_report
    end

    it "leaves an in_progress report untouched when the same error recurs" do
      first = BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      first.update!(status: :in_progress)

      recurred = BugReport.record_automatic!(error_class: "StandardError", message: "boom (again)", kind: :error, path: "/x")

      expect(recurred).to be_in_progress
    end

    # Codex review catch on PR #536: updated_at also moves when an admin merely
    # changes a ticket's status (Admin::BugReportsController#update), which would make
    # an old, unrelated report look "recent" to the dedup window if it were keyed off
    # updated_at — a different error on the same route could then wrongly fold into it.
    it "does not merge into an old report whose updated_at was bumped by an unrelated admin edit" do
      old = travel_to(1.hour.ago) do
        BugReport.record_automatic!(error_class: "StandardError", message: "boom", kind: :error, path: "/x")
      end
      old.update!(status: :in_progress)

      recent = BugReport.record_automatic!(error_class: "StandardError", message: "boom (again)", kind: :error, path: "/x")

      expect(recent.id).not_to eq(old.id)
      expect(BugReport.count).to eq(2)
    end

    it "ignores known-noise exceptions" do
      report = BugReport.record_automatic!(error_class: "ActionController::InvalidAuthenticityToken", message: "boom", kind: :error, path: "/x")

      expect(report).to be_nil
      expect(BugReport.count).to eq(0)
    end
  end
end
