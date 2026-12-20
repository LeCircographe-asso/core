# frozen_string_literal: true

module Intake
  # Compares each form with the others, the members' spreadsheet and the Circus prices, then fills its `status`
  # (ok, warn, error, known) and `issues`. Corrects nothing: what is doubtful is for a person to look up on the
  # paper. "error" is what the members' import would refuse.
  class Checker
    # Days between a form and the ones numbered just before and after.
    DATE_TOLERANCE = 14
    NEIGHBORS = 3

    # `missing_numbers`: expected, but neither on a form nor in the members' spreadsheet.
    Result = Struct.new(:counts, :missing_numbers, keyword_init: true)

    def initialize(forms, members: MembersFile.new)
      @forms = forms
      @members = members
    end

    def call
      forms.each { |form| check(form) }
      Result.new(counts: forms.pluck("status").tally, missing_numbers:)
    end

    private

    attr_reader :forms, :members

    def check(form)
      @form = form
      @issues = []
      check_number
      check_identity
      check_date
      check_contact
      check_payment
      check_other_forms
      known = check_members
      warn(:uncertain, fields: form.uncertain_fields.join(", ")) if form.uncertain_fields.any?

      form["status"] = known ? "known" : status
      form["issues"] = known ? I18n.t("intake.issues.already_in_file") : @issues.map(&:last).join(" ; ")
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
      return error(:basic_membership) unless @form.circus?

      warn(:number_out_of_range, first: EXPECTED_NUMBERS.first, last: EXPECTED_NUMBERS.last) if EXPECTED_NUMBERS.exclude?(number[:number])
      warn(:type_mismatch, type: @form["membership_type"]) if I18n.transliterate(@form["membership_type"].to_s).match?(/basique|simple/i)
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

    def check_payment
      row = @form.member_row
      error(:payment_method_unclear, value: @form["payment_method"] || "∅") unless row.payment_method
      if row.amount_cents.zero?
        error(:amount_missing, value: @form["payment_amount"] || "∅") unless row.payment_method == "offered"
      elsif circus_prices.any? && circus_prices.exclude?(row.amount_cents)
        warn(:amount_unexpected, amount: @form["payment_amount"], prices: circus_prices.map { |cents| Priceable.format_euros(cents) }.join(", "))
      end
    end

    def circus_prices
      @circus_prices ||= MembershipType.current_versions.opening_training.distinct.pluck(:price_cents).sort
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

    # true when this very form is already in the spreadsheet.
    def check_members
      same_number = members.row(@form.number)
      if same_number
        return true if same_number.same_identity?(@form.member_row)

        error(:number_of_someone_else, name: name_of(same_number))
      end

      others = members.rows - [ same_number ]
      same_person, others = others.partition { |row| row.same_identity?(@form.member_row) }
      this_year = same_person.select { |row| row.number_year == Intake.year }
      warn(:already_member, numbers: this_year.map(&:member_number).join(", ")) if this_year.any?
      shared = others.select { |row| shares_contact?(@form.member_row, row) }
      warn(:contact_in_file, names: shared.map { |row| name_of(row) }.uniq.join(", ")) if shared.any?
      false
    end

    def name_of(row) = "#{row.first_name} #{row.last_name} (#{row.member_number})"

    def by_number = @by_number ||= forms.group_by(&:number)

    def missing_numbers
      numbers = EXPECTED_NUMBERS.map { |number| format("%02dC%03d", Intake.year % 100, number) }
      numbers.reject { |number| by_number.key?(number) || members.row(number) }
    end
  end
end
