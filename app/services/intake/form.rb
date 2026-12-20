# frozen_string_literal: true

module Intake
  # One line of the sheet: what was read on a form, then the result of the check and the human review.
  class Form
    FIELDS = %w[membership_number last_name first_name birth_date email phone address postal_code city membership_type
                form_date payment_amount pass_product tickets_used uncertain_fields].freeze
    COLUMNS = [ "source_file", *FIELDS, "status", "issues", "reviewed" ].freeze
    LIST_SEPARATOR = " | "

    attr_reader :data

    def initialize(data)
      @data = COLUMNS.index_with { |column| data[column].to_s.strip.presence }
    end

    def [](column) = data.fetch(column)

    def []=(column, value)
      raise KeyError, column unless data.key?(column)

      data[column] = value.presence
    end

    # "325" => "26C325", "26u 012" => "26U012", nil when it is not a member number.
    def number
      text = self["membership_number"].to_s.upcase.gsub(/[^0-9A-Z]/, "")
      return format("%02dC%03d", Intake.year % 100, text.to_i) if text.match?(/\A\d{1,3}\z/)

      text if MemberNumbers.valid_format?(text)
    end

    def parsed_number = MemberNumbers.parse(number)

    def circus? = parsed_number&.fetch(:type_code) == "C"

    # The same form as a line of the members' CSV, to go through the same rules as that import.
    def member_row
      Imports::MemberRow.new(
        "member_number" => number || self["membership_number"], "last_name" => self["last_name"], "first_name" => self["first_name"],
        "birth_date" => self["birth_date"], "address" => self["address"], "zip_code" => self["postal_code"], "town" => self["city"],
        "phone" => self["phone"], "email" => self["email"], "amount" => self["payment_amount"], "payment_date" => self["form_date"]
      )
    end

    def date = Imports::MemberRow.parse_date(self["form_date"])

    def amount_cents = (Priceable.euros_to_cents(self["payment_amount"]) if self["payment_amount"])

    def pass? = self["pass_product"].present?

    def tickets = self["tickets_used"].to_s.split("|").map(&:strip).compact_blank

    # Only the tickets that carry a full date: the others count as used, on a day nobody knows.
    def ticket_dates = tickets.filter_map { |ticket| Imports::MemberRow.parse_date(ticket) }.uniq

    def uncertain_fields = self["uncertain_fields"].to_s.split("|").map(&:strip).compact_blank

    def reviewed? = self["reviewed"].to_s.downcase.in?(%w[1 x oui yes true])

    def ready? = self["status"] == "ok" || reviewed?
  end
end
