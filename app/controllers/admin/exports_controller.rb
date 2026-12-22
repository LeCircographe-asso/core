# frozen_string_literal: true

module Admin
  class ExportsController < BaseController
    require_permission "exports.run"

    def index
      add_breadcrumb t(".page_title"), nil
      @exports = Exports::Catalog::ALL
    end

    def show
      export_class = Exports::Catalog.fetch(params[:id])
      export = export_class.new(from: params[:from], to: params[:to], filters: params.permit(*export_class.filter_keys).to_h)
      send_export(export)
    end

    def newsletter_subscribed
      export = Exports::NewsletterSubscribers.new(unsubscribe_url: ->(token) { newsletter_unsubscribe_url(token: token) })
      send_export(export, filename: "utilisateur_newsletter.csv")
    end

    def all_users
      send_export(Exports::People.new, filename: "tous_les_utilisateurs.csv")
    end

    private

    # Every export leaves a journal entry and goes through Exports::Base (formula protection).
    def send_export(export, filename: export.filename)
      csv_data = export.to_csv
      audit_export(export)
      send_data csv_data, filename:, type: "text/csv; charset=utf-8", disposition: "attachment"
    end

    def audit_export(export)
      payload = {
        user_id: Current.user.id, export: export.class.key, version: export.class.version,
        from: export.from, to: export.to, rows: export.row_count
      }
      payload[:filters] = export.filters if export.filters.any?
      ActiveSupport::Notifications.instrument("export.admin", payload)
      Rails.logger.info("[export.audit] #{payload.map { |key, value| "#{key}=#{value}" }.join(' ')}")
    end
  end
end
