# frozen_string_literal: true

module Admin
  class DashboardController < BaseController
    include OpeningHoursHelper

    def index
      @notepad = Notepad.current.body
      @opening_hours = current_opening_hours
      @stats = build_dashboard_stats
      @recent_activity = Admin::RecentActivity.new(user: Current.user).call
    end

    private

    def build_dashboard_stats
      Admin::DashboardStatsBuilder.call
    end
  end
end
