# frozen_string_literal: true

module Intake
  # Reads again the forms that a person has corrected, and counts where the reading differs from them. Changes
  # nothing, and gives numbers only.
  class Measure
    FIELDS = %w[membership_number last_name first_name birth_date email phone address postal_code city specialty occupation form_date
                payment_amount payment_method image_rights newsletter get_involved].freeze
    # `reported`: differs, and the page would have pointed at it. `missed`: differs without a word.
    Line = Struct.new(:right, :reported, :missed, :needless, keyword_init: true)

    def initialize(scans_dir:, forms:, extractor: MembershipFormExtractor.new, limit: nil)
      @pages = Scans.new(scans_dir).pages.index_by(&:name)
      corrected = forms.select { |form| form.reviewed? && pages.key?(form["source_file"]) }
      @forms = limit ? corrected.first(limit) : corrected
      @extractor = extractor
    end

    attr_reader :forms

    # => { field => Line }. Yields the position after each form.
    def call
      lines = FIELDS.index_with { Line.new(right: 0, reported: 0, missed: 0, needless: 0) }
      forms.each_with_index do |form, index|
        page = pages.fetch(form["source_file"])
        compare(form, Form.new(extractor.call(page.read, page.read(zoom: 2)).merge("source_file" => page.name)), lines)
        yield index + 1 if block_given?
      end
      lines
    end

    private

    attr_reader :pages, :extractor

    def compare(corrected, read, lines)
      FIELDS.each do |field|
        line = lines[field]
        flagged = read.uncertain_fields.include?(field) || refused?(read, field)
        if signs(field, corrected[field]) == signs(field, read[field])
          line.right += 1
          line.needless += 1 if flagged
        else
          flagged ? line.reported += 1 : line.missed += 1
        end
      end
    end

    # The check stops a form without a payment method or an amount: the page points at them too.
    def refused?(read, field)
      case field
      when "payment_method" then read.member_row.payment_method.nil?
      when "payment_amount" then read.member_row.amount_cents.zero?
      else false
      end
    end

    def signs(field, text)
      return text.to_s if field == "email"

      signs = I18n.transliterate(text.to_s).downcase.delete("^a-z0-9")
      # Left empty or not ticked: the import reads both as a no.
      field.in?(PrintedForm::BOXES) && signs.empty? ? "non" : signs
    end
  end
end
