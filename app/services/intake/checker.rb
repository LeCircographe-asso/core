# frozen_string_literal: true

module Intake
  # Compares each form with the others, the price list and the database, then fills its `status` (ok, warn,
  # error) and `issues`. Corrects nothing: what is doubtful is for a person to look up on the paper.
  class Checker
    # Days between a form and the ones numbered just before and after.
    DATE_TOLERANCE = 14
    NEIGHBORS = 3

    # `missing_numbers`: no form has them, between the first and the last one expected.
    Result = Struct.new(:counts, :missing_numbers, keyword_init: true)

    def initialize(forms, catalogue: Catalogue.new)
      @forms = forms
      @catalogue = catalogue
    end

    def call
      forms.each { |form| check(form) }
      Result.new(counts: forms.pluck("status").tally, missing_numbers:)
    end

    private

    attr_reader :forms, :catalogue

    def check(form)
      @form = form
      @issues = []
      check_number
      check_identity
      check_date
      check_contact
      check_purchase
      check_other_forms
      imported = check_database
      warn(:uncertain, fields: form.uncertain_fields.join(", ")) if form.uncertain_fields.any?

      form["status"] = imported ? "ok" : status
      form["issues"] = imported ? I18n.t("intake.issues.already_imported") : @issues.map(&:last).join(" ; ")
    end

    def status
      levels = @issues.map(&:first)
      levels.include?(:error) ? "error" : (levels.first || :ok).to_s
    end

    def error(key, **) = @issues << [ :error, I18n.t("intake.issues.#{key}", **) ]
    def warn(key, **) = @issues << [ :warn, I18n.t("intake.issues.#{key}", **) ]

    def check_number
      return error(:number_unreadable, value: @form["membership_number"] || "∅") unless @form.number

      others = by_number[@form.number] - [ @form ]
      error(:number_taken_twice, files: others.pluck("source_file").join(", ")) if others.any?
      number = @form.parsed_number
      warn(:number_of_another_year, year: number[:year]) if number[:year].to_i != Intake.year
      warn(:number_out_of_range, first: EXPECTED_NUMBERS.first, last: EXPECTED_NUMBERS.last) if @form.circus? && EXPECTED_NUMBERS.exclude?(number[:number])
      warn(:type_mismatch, type: @form["membership_type"]) if type_written && type_written != number[:type_code]
    end

    def type_written
      case I18n.transliterate(@form["membership_type"].to_s).downcase
      when /cirque/ then "C"
      when /basique|simple/ then "U"
      end
    end

    def check_identity
      error(:name_missing) if @form["first_name"].blank? || @form["last_name"].blank?
      return (warn(:birth_date_missing) if @form.circus?) if @form["birth_date"].blank?

      error(:birth_date_invalid, value: @form["birth_date"]) unless @form.member_row.birth_date_acceptable?
    end

    def check_date
      before, after = neighbor_dates
      near = before || after
      suggestion = near ? I18n.l(near) : "?"
      return error(:date_missing, value: @form["form_date"] || "∅", suggestion:) unless @form.date
      return error(:date_in_future) if @form.date.future?

      window = @form.member_row.payment_window
      return error(:date_out_of_season, suggestion:) if window && !window.cover?(@form.date)

      early = before && @form.date < before - DATE_TOLERANCE
      late = after && @form.date > after + DATE_TOLERANCE
      warn(:date_outlier, suggestion:) if early || late
    end

    # Numbers are given in order, so are dates. The median of a few forms: one misread date does not make its
    # neighbors look wrong.
    def neighbor_dates
      series = @form.number ? series_of(@form) : []
      index = series.index(@form)
      return unless index

      [ series[0...index].select(&:date).last(NEIGHBORS), series[(index + 1)..].select(&:date).first(NEIGHBORS) ]
        .map { |neighbors| neighbors.map(&:date).sort.then { |dates| dates[dates.size / 2] } }
    end

    def series_of(form)
      @series ||= forms.select(&:number).group_by { |candidate| candidate.number[0, 3] }
                       .transform_values { |group| group.sort_by { |candidate| candidate.parsed_number[:number] } }
      @series.fetch(form.number[0, 3])
    end

    def check_contact
      email, phone, postal_code = %w[email phone postal_code].map { |field| @form[field] }
      error(:email_invalid, value: email) if email && !email.match?(Identity::EmailPolicy::FORMAT)
      error(:phone_invalid, value: phone) if phone && !phone.match?(Person::PHONE_FORMAT)
      # A spreadsheet drops the first 0 of a number.
      warn(:phone_length, value: phone) if phone&.match?(Person::PHONE_FORMAT) && !phone.start_with?("+", "00") && phone.delete("^0-9").size != 10
      warn(:postal_code_length, value: postal_code) if postal_code && !postal_code.match?(/\A\d{5}\z/)
    end

    def check_purchase
      return unless @form.number

      match = catalogue.match(@form)
      return error(:no_price) unless match.membership_type

      if @form.amount_cents.nil?
        warn(:amount_missing)
      elsif !match.exact
        warn(:amount_unexpected, amount: @form["payment_amount"], price: Priceable.format_euros(match.membership_type.price_cents + match.formula&.price_cents.to_i))
      end
      check_pass(match)
    end

    def check_pass(match)
      return (warn(:tickets_without_pass) if @form.tickets.any?) unless @form.pass?
      return error(:unknown_pass, value: @form["pass_product"]) unless match.formula
      return error(:pass_needs_circus) unless match.membership_type.opens_training?

      count = match.formula.sessions_count
      error(:too_many_tickets, used: @form.tickets.size, count:) if count && @form.tickets.size > count
      warn(:ticket_date_unlikely) if @form.date && @form.ticket_dates.any? { |date| date < @form.date || date.future? }
    end

    def check_other_forms
      row = @form.member_row
      name = identity(@form)
      same_person = forms.select { |form| form != @form && name.present? && identity(form) == name }
      warn(:same_person, files: same_person.pluck("source_file").join(", ")) if same_person.any?

      shared = forms.select { |form| form != @form && same_person.exclude?(form) && shares_contact?(row, form.member_row) }
      warn(:shared_contact, files: shared.pluck("source_file").join(", ")) if shared.any?
    end

    def identity(form) = Person.identity_key(form["first_name"], form["last_name"])

    def shares_contact?(row, other)
      (row.email.present? && row.email == other.email) || (digits(row.phone).present? && digits(row.phone) == digits(other.phone))
    end

    def digits(phone) = phone.to_s.delete("^0-9")

    # What the import would answer today. true when this very form is already in.
    def check_database
      blocked = @issues.any? { |level, _message| level == :error }
      status, message, = RowImporter.new(form: @form, catalogue:).classify
      return true if status == :duplicate && !blocked && Membership.exists?(legacy_number: @form.number)

      case status
      when :duplicate then @issues << [ :warn, message ]
      when :conflict then @issues << [ :error, message ]
      # classify stops at the first problem: those of the form itself are already listed above.
      when :error then @issues << [ :error, message ] unless blocked
      end
      false
    end

    def by_number = @by_number ||= forms.group_by(&:number)

    def missing_numbers
      read = forms.filter_map(&:parsed_number).select { |number| number[:year].to_i == Intake.year }.group_by { |number| number[:type_code] }
      circus = EXPECTED_NUMBERS.to_a - read.fetch("C", []).pluck(:number)
      basic = read.fetch("U", []).pluck(:number)
      basic = basic.any? ? (basic.min..basic.max).to_a - basic : []
      year = Intake.year % 100
      circus.map { |number| format("%02dC%03d", year, number) } + basic.map { |number| format("%02dU%03d", year, number) }
    end
  end
end
