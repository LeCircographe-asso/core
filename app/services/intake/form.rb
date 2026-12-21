# frozen_string_literal: true

module Intake
  # One line of the sheet: what was read on a form, then the result of the check and the human review.
  class Form
    FIELDS = %w[membership_number last_name first_name birth_date email phone address postal_code city
                form_date payment_amount payment_method reduced_rate_reason pass_product tickets_used occupation specialty image_rights newsletter
                get_involved emergency_contact_name emergency_contact_phone handwritten uncertain_fields].freeze
    COLUMNS = [ "source_file", *FIELDS, "status", "issues", "reviewed" ].freeze
    # Added since the first forms were read: their sheet does not have them.
    LATE_COLUMNS = %w[reduced_rate_reason].freeze
    TEXTS = %w[last_name first_name address city occupation specialty emergency_contact_name].freeze
    LIST_SEPARATOR = " | "
    # As written in the spreadsheet of 2026.
    PAYMENT_METHODS = {
      "cash" => "Espèces", "card" => "CB", "cheque" => "Chèque", "transfer" => "Virement", "offered" => "Offert", "unknown" => "Inconnu"
    }.freeze
    # In the "reviewed" column: a person decided not to import this page.
    ASIDE = "non"

    # "scan 325 à 374.pdf p.003": the forms 325 to 374, in order.
    PLACE = /(\d{1,3})\D{1,5}(\d{1,3})\.pdf p\.(\d+)\z/i
    # Another person written on the same page, added in the review page: "scan 325 à 374.pdf p.012 #2".
    EXTRA = / #\d+\z/

    attr_reader :data

    def initialize(data)
      @data = COLUMNS.index_with { |column| data[column].to_s.strip.presence }
      TEXTS.each { |field| @data[field] = Contact.text(@data[field]) }
      %w[birth_date form_date].each { |field| @data[field] = Contact.date(@data[field]) }
      %w[phone emergency_contact_phone].each { |field| @data[field] = Contact.phone(@data[field]) }
      @data["postal_code"] = Contact.postal_code(@data["postal_code"])
      @data["membership_number"] = number || @data["membership_number"]
      @data["email"] = Contact.email(@data["email"])
      @data["payment_method"] = known_payment_method || @data["payment_method"]
      @data["payment_amount"] = plain_amount || @data["payment_amount"]
    end

    def [](column) = data.fetch(column)

    def []=(column, value)
      raise KeyError, column unless data.key?(column)

      data[column] = value.presence
    end

    # Always the year, a C and three digits on these forms: "325", "26 C 358", "26<358" and "260358" (the C read as a
    # 0) all give 26C325 or 26C358. A whole number of another kind ("26U012") is kept. nil when it cannot be told.
    def number
      text = self["membership_number"].to_s.upcase.gsub(/[^0-9A-Z]/, "")
      return text if MemberNumbers.valid_format?(text)

      year = format("%02d", Intake.year % 100)
      text = text.sub(/(?<=C).{3}\z/) { |tail| tail.tr("OQDILSBZ", "00011582") }
      digits = text.delete("^0-9")
      whole = text.match?(/C\d{3}\z/) || (digits.start_with?(year) && digits.size.between?(5, 6)) || text.match?(/\A\d{1,3}\z/)
      format("#{year}C%03d", digits.last(3).to_i) if whole
    end

    # Numbers announced by the name of the PDF, nil when it has none.
    def numbers_in_file
      first, last = page_name.match(PLACE)&.values_at(1, 2)
      (first.to_i..last.to_i) if first
    end

    # The number this page should have if no form is missing before it in the file. None for a second person.
    def number_by_place
      return if numbers_in_file.nil? || extra?

      number = numbers_in_file.first + page_name[PLACE, 3].to_i - 1
      format("%02dC%03d", Intake.year % 100, number) if numbers_in_file.cover?(number)
    end

    def parsed_number = MemberNumbers.parse(number)

    # The scanned page this form is on.
    def page_name = self["source_file"].to_s.sub(EXTRA, "")

    def extra? = self["source_file"].to_s.match?(EXTRA)

    def circus? = parsed_number&.fetch(:type_code) == "C"

    # The same form as a line of the members' spreadsheet.
    def member_row
      Imports::MemberRow.new(
        **data.slice("payment_method", "occupation", "specialty", "image_rights", "newsletter", "get_involved",
                     "emergency_contact_name", "emergency_contact_phone"),
        "member_number" => number || self["membership_number"], "last_name" => self["last_name"], "first_name" => self["first_name"],
        "birth_date" => self["birth_date"], "address" => self["address"], "zip_code" => self["postal_code"], "town" => self["city"],
        "phone" => self["phone"], "email" => self["email"], "amount" => self["payment_amount"], "payment_date" => self["form_date"]
      )
    end

    # "CB", "en liquide" => the word of the spreadsheet, nil when it is none of them.
    def known_payment_method = PAYMENT_METHODS[member_row.payment_method]

    # "10€", "10,00" => "10", nil when it is not an amount.
    def plain_amount
      cents = member_row.amount_cents
      return unless cents.positive?

      (cents % 100).zero? ? (cents / 100).to_s : format("%.2f", cents / 100.0).tr(".", ",")
    end

    def date = Imports::MemberRow.parse_date(self["form_date"])

    def uncertain_fields = self["uncertain_fields"].to_s.split("|").map(&:strip) & FIELDS

    def reviewed? = self["reviewed"].to_s.downcase.in?(%w[1 x oui yes true])

    # The members' import only knows Circus memberships. "known": already in the members' spreadsheet.
    # "error" is never ready, even reviewed: the import would refuse it.
    def ready?
      circus? && !set_aside? && (self["status"] == "ok" || (self["status"] == "warn" && reviewed?))
    end

    def set_aside? = self["reviewed"].to_s.downcase == ASIDE

    # Where the form stands for the person who reads them again.
    def state
      return "aside" if set_aside?
      return "known" if self["status"] == "known"

      ready? ? "ready" : "todo"
    end
  end
end
