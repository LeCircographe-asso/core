# frozen_string_literal: true

module Admin
  # Détail lisible d'une entrée du journal : libellés traduits, montants en euros, oui / non.
  module JournalHelper
    def journal_details(entry)
      entry.data.map { |key, value| "#{journal_field_label(key)} : #{journal_field_value(key, value)}" }.join(" · ")
    end

    private

    def journal_field_label(key)
      t("admin.journal_entries.index.fields.#{key}", default: key.to_s.delete_suffix("_id").tr("_", " ").capitalize)
    end

    def journal_field_value(key, value)
      case value
      when true, false then t(value ? "admin.journal_entries.index.yes" : "admin.journal_entries.index.no")
      when Hash, Array then value.to_json
      when Numeric then key.to_s.end_with?("_cents") ? number_to_currency(value / 100.0, unit: "€", separator: ",", delimiter: " ", format: "%n %u") : value
      else value
      end
    end
  end
end
