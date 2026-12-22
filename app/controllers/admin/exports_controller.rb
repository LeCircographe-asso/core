# frozen_string_literal: true

module Admin
  class ExportsController < BaseController
    require "csv"

    require_permission "exports.run"

    def index
      add_breadcrumb t(".page_title"), nil
      @exports = Exports::Catalog::ALL
    end

    def show
      export_class = Exports::Catalog.fetch(params[:id])
      export = export_class.new(from: params[:from], to: params[:to], filters: params.permit(*export_class.filter_keys).to_h)
      csv_data = export.to_csv
      audit_export(export)
      send_data csv_data, filename: export.filename, type: "text/csv; charset=utf-8", disposition: "attachment"
    end

    def newsletter_subscribed
      subscribers = NewsletterSubscriber.subscribed.includes(:person).order(:email)
      csv_data = users_to_csv_newsletter(subscribers)
      send_data csv_data, filename: "utilisateur_newsletter.csv", type: "text/csv", disposition: "attachment"
    end

    def all_users
      people = Person.active.includes(:newsletter_subscriber, :user).order(:last_name, :first_name)
      csv_data = users_to_csv(people)
      send_data csv_data, filename: "tous_les_utilisateurs.csv", type: "text/csv", disposition: "attachment"
    end

    private

    def audit_export(export)
      payload = {
        user_id: Current.user.id, export: export.class.key, version: export.class.version,
        from: export.from, to: export.to, rows: export.row_count
      }
      payload[:filters] = export.filters if export.filters.any?
      ActiveSupport::Notifications.instrument("export.admin", payload)
      Rails.logger.info("[export.audit] #{payload.map { |key, value| "#{key}=#{value}" }.join(' ')}")
    end

    def users_to_csv(people)
      return "" if people.empty?

      CSV.generate(headers: true) do |csv|
        csv << %i[id first_name last_name email email_address birth_date address zip_code town phone occupation specialty newsletter_subscribed created_at]
        people.each do |person|
          csv << [
            person.id,
            person.first_name,
            person.last_name,
            person.email,
            person.user&.email_address,
            person.birth_date,
            person.address,
            person.zip_code,
            person.town,
            person.phone,
            person.occupation,
            person.specialty,
            person.newsletter_subscribed?,
            person.created_at
          ]
        end
      end
    end

    def users_to_csv_newsletter(subscribers)
      return "" if subscribers.empty?

      CSV.generate(headers: true) do |csv|
        csv << %i[first_name last_name email unsubscribe_url]
        subscribers.each do |subscriber|
          csv << [ subscriber.person&.first_name, subscriber.person&.last_name, subscriber.email,
                   (newsletter_unsubscribe_url(token: subscriber.unsubscribe_token) if subscriber.unsubscribe_token) ]
        end
      end
    end
  end
end
