# frozen_string_literal: true

module Intake
  # Reads one scanned form: image bytes => Hash with the keys of Form::FIELDS, as strings ready for the sheet.
  class MembershipFormExtractor
    ASKED_FIELDS = (Form::FIELDS - %w[reduced_rate_reason handwritten uncertain_fields]).freeze
    YES_NO = %w[image_rights newsletter get_involved].freeze
    # The printed form has no place for a contribution: the models copy something else there.
    NOT_PRINTED = %w[pass_product tickets_used].freeze
    # Written by hand: read three times, and kept when two readings agree. The models do not know when they are
    # wrong, but seldom make the same mistake.
    COMPARED = %w[membership_number last_name first_name birth_date email phone address postal_code city specialty form_date].freeze
    # Seen on the enlarged part of the page.
    ENLARGED = (COMPARED - %w[form_date]).freeze
    # One sign wrong and they are useless: reported as soon as one reading differs.
    EXACT = %w[membership_number birth_date email phone postal_code].freeze
    SECOND_MODEL = "qwen2.5vl:7b"

    SCHEMA = {
      type: "object",
      # No list of allowed answers for the ticks and the payment: with one, a ticked "oui" was read as "non".
      properties: ASKED_FIELDS.index_with { { type: "string" } }.merge(
        "tickets_used" => { type: "array", items: { type: "string" } }
      ),
      required: ASKED_FIELDS
    }.freeze

    ENLARGED_SCHEMA = { type: "object", properties: ENLARGED.index_with { { type: "string" } }, required: ENLARGED }.freeze

    WRITING_RULES = <<~TEXT
      - The dotted lines are only there to write on: never copy their dots.
      - membership_number: 26C followed by three digits and without any space, for example "26C358". The C may look like
        "<" or "(".
      - email: an email address without spaces, often in capitals.
      - phone: ten digits. postal_code: five digits.
    TEXT

    ENLARGED_PROMPT = <<~TEXT
      This is the handwritten part of a French membership form, enlarged. The framed number at the top is
      membership_number. Read each line letter by letter. Copy what is written, and leave out the words that are crossed
      out. Leave a field empty ("") when nothing is written.

      #{WRITING_RULES.strip}
      - last_name is after "Nom", first_name after "Prénom", birth_date after "Date de naissance" (DD/MM/YYYY).
      - specialty is after "Spécialité(s) ou discipline(s) pratiquée(s)".
    TEXT

    PROMPT = <<~TEXT
      This is a scanned paper membership form of a French circus association, filled in by hand. Most are printed
      forms; some are a plain sheet of paper written entirely by hand, without labels or in another order: then tell
      each field from its content.
      Copy what is written. Never complete or correct anything. Leave out the words that are crossed out, and copy
      what is written next to them instead.

      - Leave a field empty ("") when nothing is written.
      - When something is written but hard to read, give your best reading.
      #{WRITING_RULES.strip}
      - birth_date, form_date: French dates are day/month/year. Answer as DD/MM/YYYY. form_date is the date of the
        signature or payment, not the birth date.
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

    # `larger`: the same page drawn larger, for the handwriting.
    def call(image, larger = image)
      printed = PrintedForm.new(image)
      fields = ask(client, image, PROMPT, SCHEMA, ASKED_FIELDS)
      handwriting = printed.handwriting(larger)
      readings = [ (ask(client, handwriting, ENLARGED_PROMPT, ENLARGED_SCHEMA, ENLARGED) if handwriting), fields, ask(second_client, image, PROMPT, SCHEMA, ASKED_FIELDS) ].compact
      disputed = settle(fields, readings)
      marks = printed.read
      return fields.merge("handwritten" => "oui", "uncertain_fields" => list(disputed)) unless marks

      fields.merge(marked(marks, fields["occupation"]), "handwritten" => "non", "uncertain_fields" => list(disputed | marks.doubtful))
    end

    private

    attr_reader :client, :second_client

    def ask(reader, image, prompt, schema, asked)
      answer = reader.read_image(image, prompt:, schema:)
      written = asked.index_with do |field|
        next yes_no(clean(answer[field])) if field.in?(YES_NO)

        field == "tickets_used" ? list(Array(answer[field]).filter_map { |item| clean(item) }) : clean(answer[field])
      end
      # As the sheet will hold them: without the dots of the lines, the number in its only form.
      Form.new(written).data.slice(*asked)
    end

    # Takes for each field what most readings say, and gives the fields still open to doubt.
    def settle(fields, readings)
      COMPARED.select do |field|
        votes = readings.select { |reading| reading.key?(field) }.group_by { |reading| same_key(field, reading[field]) }.values
        # The enlarged reading comes first: it wins when none agrees.
        winners = votes.max_by.with_index { |group, index| [ group.size, -index ] }
        fields[field] = winners.first[field]
        field.in?(EXACT) ? votes.many? : winners.one? && votes.many?
      end
    end

    def list(items) = items.join(Form::LIST_SEPARATOR)

    # An accent, a space or a capital is no disagreement, except for an email where every sign counts.
    def same_key(field, text) = field == "email" ? text.to_s : letters(text)

    def letters(text) = I18n.transliterate(text.to_s).downcase.delete("^a-z0-9")

    # On the printed form, the ink around the words decides: the models always find something ringed. Of their own
    # answer, a profession written by hand is kept ("Autre : …"), and so is one printed job when the ink is unclear:
    # many people write their job over the printed list. The page then points at it.
    def marked(marks, profession)
      answers = marks.answers.merge(NOT_PRINTED.index_with(nil))
      jobs = printed_jobs(profession)
      answers["occupation"] ||= profession if jobs.none? || (jobs.one? && marks.doubtful.include?("occupation"))
      answers
    end

    # Several when the model copied the whole printed list.
    def printed_jobs(text)
      PrintedForm::CHOICES["occupation"].keys.select { |job| letters(text).include?(letters(job)) }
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
