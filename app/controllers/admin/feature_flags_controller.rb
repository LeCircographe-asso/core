# frozen_string_literal: true

module Admin
  class FeatureFlagsController < BaseController
    require_permission "feature_flags.manage"

    HISTORY_SIZE = 10

    def index
      @switches, @locked_flags = FeatureFlag.all.partition(&:switchable?)
      @changes = FeatureFlagChange.recent.includes(changed_by_user: :person).limit(HISTORY_SIZE)
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t(".title"), nil
    end

    def update
      key = FeatureFlag::SWITCHES.keys.find { |switch| switch.to_s == params[:key] }
      raise ActiveRecord::RecordNotFound unless key

      enabled = params.expect(:enabled) == "true"
      FeatureFlag.switch!(key, enabled:, by: current_user)

      name = t("admin.feature_flags.index.flags.#{key}.name")
      redirect_to admin_feature_flags_path, notice: t(enabled ? ".enabled" : ".disabled", name:), status: :see_other
    end
  end
end
