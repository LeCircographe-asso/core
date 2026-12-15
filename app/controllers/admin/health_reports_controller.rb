# frozen_string_literal: true

module Admin
  class HealthReportsController < BaseController
    require_permission "data_health.review"
    before_action :set_breadcrumbs

    def index
      report = Admin::HealthReport.new.call

      @users_without_person = report.users_without_person
      @users_without_person_count = report.users_without_person_count
      @people_without_user = report.people_without_user
      @people_without_user_count = report.people_without_user_count
      @payments_without_person = report.payments_without_person
      @payments_without_person_count = report.payments_without_person_count
      @payments_without_lines = report.payments_without_lines
      @payments_without_lines_count = report.payments_without_lines_count
      @payments_with_mismatched_totals = report.payments_with_mismatched_totals
      @payments_with_mismatched_totals_count = report.payments_with_mismatched_totals_count
      @legacy_donation_lines = report.legacy_donation_lines
      @legacy_donation_lines_count = report.legacy_donation_lines_count
      @contribution_invariant_issues = report.contribution_invariant_issues
      @contribution_invariant_issues_count = report.contribution_invariant_issues_count
      @duplicate_people_by_email_count = report.duplicate_people_by_email_count
      @duplicate_people_by_phone_count = report.duplicate_people_by_phone_count
      @duplicate_people_by_email_groups = report.duplicate_people_by_email.group_by { |person| person.email.to_s.downcase }
      @duplicate_people_by_phone_groups = report.duplicate_people_by_phone.group_by { |person| person.phone.to_s }
      @list_limit = Admin::HealthReport::MAX_LIST
      @people_review = Admin::PeopleReview.new.call

      add_breadcrumb I18n.t("breadcrumbs.admin.health_reports.integrity_report"), nil
    end

    private

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end
  end
end
