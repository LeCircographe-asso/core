# frozen_string_literal: true

module Intake
  # Reads one scanned form: image bytes => Hash with the keys of Form::FIELDS, as strings ready for the sheet.
  class MembershipFormExtractor
    LISTS = %w[tickets_used uncertain_fields].freeze
    READ_FIELDS = (Form::FIELDS - %w[uncertain_fields]).freeze

    SCHEMA = {
      type: "object",
      properties: Form::FIELDS.index_with { { type: "string" } }.merge(
        "tickets_used" => { type: "array", items: { type: "string" } },
        "uncertain_fields" => { type: "array", items: { type: "string", enum: READ_FIELDS } }
      ),
      required: Form::FIELDS
    }.freeze

    PROMPT = <<~TEXT
      This is a scanned paper membership form of a French circus association, filled in by hand.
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
      - payment_method: how it was paid, as written or ticked (espèces, chèque, carte, virement, offert), or "".
      - image_rights, newsletter, get_involved (wants to help the association): "oui" or "non" as ticked, or "" when
        nothing is ticked.
      - emergency_contact_name, emergency_contact_phone: the person to call in an emergency, or "".
      - pass_product: the training pass bought with the membership (journée, trimestre, année, carnet de 10), or "".
      - tickets_used: one item per used ticket or ticked box of the pass. The item is its date as DD/MM/YYYY when
        day, month and year are written, otherwise "x". An empty list if none is used.
    TEXT

    def initialize(client: OllamaClient.new)
      @client = client
    end

    def call(image)
      answer = client.read_image(image, prompt: PROMPT, schema: SCHEMA)
      Form::FIELDS.index_with do |field|
        next clean(answer[field]) unless field.in?(LISTS)

        Array(answer[field]).filter_map { |item| clean(item) }.join(Form::LIST_SEPARATOR)
      end
    end

    private

    attr_reader :client

    # One line per cell, and no "null" typed by the model.
    def clean(value)
      text = value.to_s.squish
      text unless text.empty? || text.match?(/\A(null|none|n\/a)\z/i)
    end
  end
end
