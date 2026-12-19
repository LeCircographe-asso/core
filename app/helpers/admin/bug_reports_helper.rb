# frozen_string_literal: true

module Admin
  module BugReportsHelper
    KIND_BADGES = {
      "user_report" => "bg-brand-accent/10 text-brand-accent",
      "server_error" => "bg-red-100 text-red-800",
      "not_found" => "bg-gray-100 text-gray-700"
    }.freeze

    def bug_report_filter_link(label, count, path, current:)
      colors = current ? "border-brand-accent bg-brand-accent text-white" : "border-brand-primary/40 bg-white text-brand-primary hover:bg-brand-primary/10"
      link_to path, class: "inline-flex min-h-11 shrink-0 items-center gap-2 whitespace-nowrap rounded-full border px-3 text-sm font-medium sm:min-h-9 #{colors}",
                    aria: { current: ("true" if current) } do
        safe_join([ label, tag.span(count, class: "text-xs tabular-nums") ], " ")
      end
    end

    def bug_report_kind_badge(bug_report)
      tag.span(t("admin.bug_reports.kinds.#{bug_report.kind}"),
               class: "inline-flex shrink-0 items-center rounded-full px-2.5 py-0.5 text-xs font-semibold #{KIND_BADGES.fetch(bug_report.kind)}")
    end

    # A page not found is named by its address alone: the badge already says the rest.
    def bug_report_title(bug_report)
      bug_report.not_found? && bug_report.page_url.present? ? bug_report.page_url : bug_report.note
    end

    # The message of an automatic report, unless it only repeats the address.
    def bug_report_message(bug_report)
      message = bug_report.js_errors&.first&.dig("message") if bug_report.automatic?
      message unless message.to_s.start_with?("No route matches")
    end

    def bug_report_details_label(bug_report)
      return t("admin.bug_reports.technical_detail") if bug_report.automatic? || bug_report.js_errors.blank?

      t("admin.bug_reports.js_errors_toggle", count: bug_report.js_errors.size)
    end

    # "Mobile · PWA · 390×844", for the reports sent from the widget.
    def bug_report_device(bug_report)
      return if bug_report.device_type.blank?

      [
        t("admin.bug_reports.device_types.#{bug_report.device_type}"),
        (t("admin.bug_reports.display_modes.#{bug_report.display_mode}") if bug_report.display_mode.present?),
        ("#{bug_report.viewport_width}×#{bug_report.viewport_height}" if bug_report.viewport_width.present?)
      ].compact.join(" · ")
    end
  end
end
