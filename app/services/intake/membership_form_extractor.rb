# frozen_string_literal: true

module Intake
  # Reads one scanned form: image bytes => Hash with the keys of Form::FIELDS, as strings ready for the sheet.
  class MembershipFormExtractor
    ASKED_FIELDS = (Form::FIELDS - %w[handwritten uncertain_fields]).freeze
    YES_NO = %w[image_rights newsletter get_involved].freeze
    # The printed form has no place for a contribution: the models copy something else there.
    NOT_PRINTED = %w[pass_product tickets_used].freeze
    # What a second model reads too. The models do not know when they are wrong, but seldom make the same mistake.
    COMPARED = %w[membership_number last_name first_name birth_date email phone address postal_code city form_date].freeze
    SECOND_MODEL = "qwen2.5vl:7b"

    SCHEMA = {
      type: "object",
      # No list of allowed answers for the ticks and the payment: with one, a ticked "oui" was read as "non".
      properties: ASKED_FIELDS.index_with { { type: "string" } }.merge(
        "tickets_used" => { type: "array", items: { type: "string" } }
      ),
      required: ASKED_FIELDS
    }.freeze

    PROMPT = <<~TEXT
      This is a scanned paper membership form of a French circus association, filled in by hand. Most are printed
      forms; some are a plain sheet of paper written entirely by hand, without labels or in another order: then tell
      each field from its content.
      Copy what is written. Never complete or correct anything. Leave out the words that are crossed out, and copy
      what is written next to them instead.

      - Leave a field empty ("") when nothing is written.
      - When something is written but hard to read, give your best reading.
      - membership_number: exactly as written, for example "325" or "26U012".
      - birth_date, form_date: French dates are day/month/year. Answer as DD/MM/YYYY. form_date is the date of the
        signature or payment, not the birth date.
      - email, phone, postal_code: exactly as written.
      - payment_amount: the amount paid for the membership, digits only, for example "10" or "19,50". If only one total
        is written, copy the total.
      - payment_method: how it was paid, as written or ticked ("en liquide" is Espèces, "CB" is Carte), or "".
      - image_rights, newsletter, get_involved (wants to help the association): "oui" or "non" as ticked or ringed,
        or "" when nothing is.
      - emergency_contact_name, emergency_contact_phone: the person to call in an emergency, or "".
    TEXT

    def initialize(client: OllamaClient.new, second_client: OllamaClient.new(model: ENV.fetch("INTAKE_SECOND_MODEL", SECOND_MODEL)))
      @client = client
      @second_client = second_client
    end

    def call(image)
      fields = ask(client, image)
      other = ask(second_client, image)
      disputed = COMPARED.reject { |field| same?(field, fields[field], other[field]) }
      marks = PrintedForm.new(image).read
      return fields.merge("handwritten" => "oui", "uncertain_fields" => list(disputed)) unless marks

      fields.merge(marked(marks, fields["occupation"]), "handwritten" => "non", "uncertain_fields" => list(disputed | marks.doubtful))
    end

    private

    attr_reader :client, :second_client

    def ask(reader, image)
      answer = reader.read_image(image, prompt: PROMPT, schema: SCHEMA)
      ASKED_FIELDS.index_with do |field|
        next yes_no(clean(answer[field])) if field.in?(YES_NO)

        field == "tickets_used" ? list(Array(answer[field]).filter_map { |item| clean(item) }) : clean(answer[field])
      end
    end

    def list(items) = items.join(Form::LIST_SEPARATOR)

    def same?(field, one, other)
      return Imports::MemberRow.parse_date(one) == Imports::MemberRow.parse_date(other) if field.end_with?("_date") && one && other

      # An accent, a space or a capital is no disagreement, except for an email where every sign counts.
      [ one, other ].map { |text| field == "email" ? text.to_s.downcase.delete(" ") : letters(text) }.uniq.one?
    end

    def letters(text) = I18n.transliterate(text.to_s).downcase.delete("^a-z0-9")

    # On the printed form, the ink around the words decides: the models always find something ringed. Of their own
    # answer, only a profession written by hand is kept ("Autre : …").
    def marked(marks, profession)
      answers = marks.answers.merge(NOT_PRINTED.index_with(nil))
      answers["occupation"] ||= profession unless printed_job?(profession) || marks.doubtful.include?("occupation")
      answers
    end

    # Also true when the model copied the whole printed list.
    def printed_job?(text)
      PrintedForm::CHOICES["occupation"].keys.any? { |job| letters(text).include?(letters(job)) }
    end

    # The words the members' import understands. Anything else stays as it is, for the check to report.
    def yes_no(text)
      case text
      when /\A(oui|ok|yes|x)\b/i then "oui"
      when /\A(non|no)\b/i then "non"
      else text
      end
    end

    # One line per cell, and no "null" typed by the model.
    def clean(value)
      text = value.to_s.squish
      text unless text.empty? || text.match?(/\A(null|none|n\/a)\z/i)
    end
  end
end
