# frozen_string_literal: true

require "csv"

module Intake
  # Writes the forms that are ready as lines of the members' spreadsheet of 2026 ("2026_Export_CSV"): same columns,
  # same order, same way of writing, only the members it does not have yet. To import from the admin, or to paste
  # under the last line of the spreadsheet.
  class Exporter
    HEADERS = [
      "N° adhérent", "N° adhérent fiche", "Nom", "Prénom", "Date de naissance", "Adresse", "Code postal", "Ville", "Téléphone",
      "Email", "Profession", "Spécialité", "Droit à l'image", "Newsletter", "S'investir dans le projet", "Montant payé",
      "Type de paiement", "Date", "Remarques"
    ].freeze

    # One more column at the end, that the import knows by its header.
    REASON = Imports::MemberRow::SHEET_HEADERS.fetch(:reduced_rate_reason)
    # Not written until the association decides to keep it: it says something about a person's health.
    KEPT_BACK = [ "Situation Handicap" ].freeze

    def initialize(forms, path:, members: MembersFile.new)
      @forms = forms
      @path = Pathname(path)
      @members = members
    end

    # => the forms written, in the order of their numbers.
    def call
      ready = forms.select(&:ready?).sort_by { |form| form.parsed_number[:number] }
      # As Google Sheets exports it: commas, no BOM, Windows line ends.
      Sheet.save(path, CSV.generate(row_sep: "\r\n") do |csv|
        csv << headers
        ready.each { |form| csv << headers.zip(line(form)).map { |header, value| Sheet.guard(header == REASON ? reason(form) : value) } }
      end)
      ready
    end

    private

    attr_reader :forms, :path, :members

    # Those of the spreadsheet at hand, as long as it still begins with the columns that the import reads.
    def headers
      @headers ||= members.headers.then { |found| found && found.size >= HEADERS.size ? found : HEADERS } | [ REASON ]
    end

    def line(form)
      row = form.member_row
      [
        members.line_index(form.number) || form.parsed_number[:number], form.number, row.last_name.upcase, name(row.first_name),
        row.birth_date&.iso8601, row.address, row.zip_code, row.town&.upcase, row.phone, form["email"]&.upcase,
        row.occupation, row.specialty&.upcase_first, answer(form["image_rights"]), answer(form["newsletter"]), answer(form["get_involved"]),
        form["payment_amount"], form["payment_method"], form.date.iso8601, remarks(form)
      ]
    end

    # "JEAN-PAUL" => "Jean-Paul"; "Anne-Lise de B" stays as it is.
    def name(text) = text.in?([ text.upcase, text.downcase ]) ? text.downcase.gsub(/\p{L}+/, &:capitalize) : text

    def reason(form) = form["reduced_rate_reason"].presence_in(Person::REDUCED_RATE_REASONS - KEPT_BACK)

    def answer(text) = text&.capitalize

    # What the form says and the spreadsheet has no column for.
    def remarks(form)
      { "emergency_contact_name" => "emergency_contact_phone", "pass_product" => "tickets_used" }.filter_map do |field, detail|
        values = [ form[field], form[detail] ].compact
        "#{I18n.t("intake.fields.#{field}")} : #{values.join(', ')}" if values.any?
      end.join(" ; ").presence
    end
  end
end
