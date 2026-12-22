# frozen_string_literal: true

module Admin
  # Durées affichées sur le rapport d'import (carte d'avancement).
  module ImportRunsHelper
    def import_duration(seconds)
      seconds = seconds.to_i
      return t("admin.import_runs.progress.seconds", count: seconds) if seconds < 60

      t("admin.import_runs.progress.minutes_seconds", minutes: seconds / 60, seconds: seconds % 60)
    end

    def import_time_left(seconds)
      return t("admin.import_runs.progress.less_than_a_minute") if seconds <= 60

      t("admin.import_runs.progress.minutes_left", count: (seconds / 60.0).ceil)
    end
  end
end
