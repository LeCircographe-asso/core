# frozen_string_literal: true

module Intake
  # Reads one scanned form: image bytes => Hash with the keys of Form::FIELDS, as strings ready for the sheet.
  class MembershipFormExtractor
    LISTS = %w[tickets_used uncertain_fields].freeze
    ASKED_FIELDS = (Form::FIELDS - %w[handwritten]).freeze
    READ_FIELDS = (ASKED_FIELDS - %w[uncertain_fields]).freeze
    YES_NO = %w[image_rights newsletter get_involved].freeze

    SCHEMA = {
      type: "object",
      # No list of allowed answers for the ticks and the payment: with one, a ticked "oui" was read as "non".
      properties: ASKED_FIELDS.index_with { { type: "string" } }.merge(
        "tickets_used" => { type: "array", items: { type: "string" } },
        "uncertain_fields" => { type: "array", items: { type: "string", enum: READ_FIELDS } }
      ),
      required: ASKED_FIELDS
    }.freeze

    PROMPT = <<~TEXT
      This is a scanned paper membership form of a French circus association, filled in by hand. Most are printed
      forms; some are a plain sheet of paper written entirely by hand, without labels or in another order: then tell
      each field from its content.
      Copy what is written. Never complete or correct anything.

      - Leave a field empty ("") when nothing is written.
      - When something is written but hard to read, give your best reading and add the name of the field to
        uncertain_fields.
      - membership_number: exactly as written, for example "325" or "26U012".
      - birth_date, form_date: French dates are day/month/year. Answer as DD/MM/YYYY. form_date is the date of the
        signature or payment, not the birth date.
      - email, phone, postal_code: exactly as written.
      - membership_type: the membership that is ticked or written, with "réduit" if it is the reduced rate.
      - payment_amount: the amount paid for the membership, digits only, for example "10" or "19,50". If only one total
        is written, copy the total.
      - payment_method: how it was paid, as written or ticked ("en liquide" is Espèces, "CB" is Carte), or "".
      - image_rights, newsletter, get_involved (wants to help the association): "oui" or "non" as ticked, or "" when
        nothing is ticked.
      - emergency_contact_name, emergency_contact_phone: the person to call in an emergency, or "".
    TEXT

    # Asked apart: the model cannot say whether a sheet is printed, but it sees whether it has boxes to tick.
    BOXES_SCHEMA = { type: "object", properties: { tick_boxes: { type: "integer" } }, required: %w[tick_boxes] }.freeze
    BOXES_PROMPT = "Count the square tick boxes drawn on this sheet, ticked or not. Answer 0 when there is none."

    def initialize(client: OllamaClient.new)
      @client = client
    end

    def call(image)
      answer = client.read_image(image, prompt: PROMPT, schema: SCHEMA)
      fields = ASKED_FIELDS.index_with do |field|
        next yes_no(clean(answer[field])) if field.in?(YES_NO)
        next clean(answer[field]) unless field.in?(LISTS)

        Array(answer[field]).filter_map { |item| clean(item) }.join(Form::LIST_SEPARATOR)
      end
      fields.merge("handwritten" => handwritten(image))
    end

    private

    attr_reader :client

    def handwritten(image)
      client.read_image(image, prompt: BOXES_PROMPT, schema: BOXES_SCHEMA)["tick_boxes"] == 0 ? "oui" : "non"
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
