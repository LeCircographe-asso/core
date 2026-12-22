# frozen_string_literal: true

module Intake
  # Compares what the ink says on the printed form with what a person validated, for the ringed and ticked answers
  # only. No AI, so it takes seconds. Gives page names, printed answers and the ink measured: never the handwriting.
  class InkCheck
    FIELDS = (PrintedForm::CHOICES.keys + PrintedForm::BOXES.keys).freeze
    # A profession written by hand: the ink has nothing to say about it, and it is not shown.
    WRITTEN = "(written by hand)"

    Gap = Struct.new(:page, :field, :validated, :read, :ink, keyword_init: true)
    # `not_printed`: pages where the printed lines were not found. `box_levels`: { field => { "oui" => [ink…], "non" => […] } }.
    Result = Struct.new(:looked_at, :not_printed, :gaps, :box_levels, keyword_init: true)

    def initialize(scans_dir:, forms:)
      pages = Scans.new(scans_dir).pages.index_by(&:name)
      @pairs = forms.select { |form| form.reviewed? && pages.key?(form["source_file"]) }.map { |form| [ form, pages.fetch(form["source_file"]) ] }
    end

    def looked_at = pairs.size

    # Yields the position after each page.
    def call
      result = Result.new(looked_at:, not_printed: [], gaps: [], box_levels: PrintedForm::BOXES.keys.index_with { Hash.new { |levels, answer| levels[answer] = [] } })
      pairs.each_with_index do |(form, page), index|
        compare(form, page, result)
        yield index + 1 if block_given?
      end
      result
    end

    private

    attr_reader :pairs

    def compare(form, page, result)
      printed = PrintedForm.new(page.read)
      reading = printed.read
      return result.not_printed << page.name unless reading

      FIELDS.each do |field|
        validated = shown(field, form[field])
        ink = field.in?(PrintedForm::BOXES) ? printed.box_ink(field) : printed.scores(field)
        result.box_levels[field][letters(validated)] << ink if field.in?(PrintedForm::BOXES)
        next if same?(validated, reading.answers[field])

        result.gaps << Gap.new(page: page.name, field:, validated:, read: reading.answers[field], ink:)
      end
    end

    def shown(field, value)
      return value unless field == "occupation" && value
      return value if PrintedForm::CHOICES["occupation"].key?(value)

      PrintedForm::CHOICES["occupation"].keys.find { |job| letters(job) == letters(value) } || WRITTEN
    end

    # No gap: a profession written by hand or "Inconnu" where nothing is ringed, an empty box left empty.
    def same?(validated, read)
      letters(validated) == letters(read) || (read.nil? && validated.in?([ WRITTEN, Form::PAYMENT_METHODS["unknown"] ])) || (validated.nil? && read == "non")
    end

    def letters(text) = I18n.transliterate(text.to_s).downcase.delete("^a-z0-9")
  end
end
