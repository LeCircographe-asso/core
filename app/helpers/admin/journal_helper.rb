# frozen_string_literal: true

module Admin
  # Détail lisible d'une entrée du journal : libellés traduits, montants en euros, oui / non.
  module JournalHelper
    def journal_details(entry)
      entry.data.map { |key, value| "#{journal_field_label(entry.event, key)} : #{journal_field_value(key, value)}" }.join(" · ")
    end

    private

    # Un libellé propre à l'action (ex. la période d'un export) passe avant le libellé commun.
    def journal_field_label(event, key)
      scope = "admin.journal_entries.index"
      t("#{scope}.event_fields.#{event.tr('.', '_')}.#{key}",
        default: [ :"#{scope}.fields.#{key}", key.to_s.delete_suffix("_id").tr("_", " ").capitalize ])
    end

    def journal_field_value(key, value)
      return t("payment_methods.#{value}", default: value.to_s) if key.to_s == "payment_method" && value.present?

      case value
      when true, false then t(value ? "admin.journal_entries.index.yes" : "admin.journal_entries.index.no")
      when Hash, Array then value.to_json
      when Numeric then key.to_s.end_with?("_cents") ? euros(value, decimals: true) : value
      else value
      end
    end
  end
end
