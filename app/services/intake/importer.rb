# frozen_string_literal: true

module Intake
  # Imports the forms that are "ok" or reviewed, one transaction each. Running it again is safe: a form already
  # imported is a duplicate. A dry run does everything for real, then rolls the whole lot back.
  class Importer
    REPORT_COLUMNS = %w[source_file number result message].freeze

    def initialize(forms, dry_run: false)
      @forms = forms
      @dry_run = dry_run
    end

    # => one Hash per form, with the keys of REPORT_COLUMNS.
    def call
      return forms.map { |form| import(form) } unless dry_run

      results = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        results = forms.map { |form| import(form) }
        raise ActiveRecord::Rollback
      end
      results
    end

    private

    attr_reader :forms, :dry_run

    def import(form)
      return report(form, "not_ready", form["issues"]) unless form.ready?
      return report(form, "error", I18n.t("intake.issues.number_unreadable", value: form["membership_number"] || "∅")) unless form.number

      result, message, = RowImporter.new(form:).import!
      report(form, result.to_s, message)
    end

    def report(form, result, message)
      { "source_file" => form["source_file"], "number" => form.number, "result" => result, "message" => message }
    end
  end
end
