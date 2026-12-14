# frozen_string_literal: true

module Admin
  # Journal des actions sensibles (lecture seule). Admin : travail courant ; super admin : tout.
  class JournalEntriesController < BaseController
    require_permission "journal.read"

    def index
      @events = JournalEntry.events_visible_to(current_user)
      entries = JournalEntry.visible_to(current_user).recent.includes(:person, actor: :person)
      entries = entries.where(event: params[:event]) if @events.include?(params[:event])
      @pagy, @entries = pagy(entries, limit: 50)

      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb t(".title"), nil
    end
  end
end
