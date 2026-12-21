# frozen_string_literal: true

module Intake
  # Those who were members before: a form close to one of them was probably misread where it differs. Reads every
  # "adherents*.csv" of the data folder (adherents.csv, adherents_2025.csv...).
  class KnownPeople
    # Differences in signs that look like a misreading, not like a new address or another person.
    NEAR = { "last_name" => 2, "first_name" => 2, "birth_date" => 2, "email" => 3, "phone" => 2 }.freeze

    def initialize(dir)
      @rows = Pathname(dir).glob("adherents*.csv").sort.flat_map { |path| MembersFile.new(path).rows }.map { |row| Person.new(values(row)) }
    end

    Person = Struct.new(:values) { delegate :[], to: :values }

    # { field => what the known person has }, only where the form differs a little or is empty.
    def corrections(form)
      known = find(form)
      return {} unless known

      NEAR.keys.select { |field| known[field] && signs(field, form[field]) != signs(field, known[field]) }
          .select { |field| form[field].nil? || near?(field, form[field], known[field]) }.index_with { |field| known[field] }
    end

    private

    attr_reader :rows

    # The name must be close, and something else the same. Two different people: nobody.
    def find(form)
      found = rows.select { |known| name_near?(form, known) && same_detail?(form, known) }
      found.last if found.map { |known| [ signs("last_name", known["last_name"]), signs("first_name", known["first_name"]) ] }.uniq.one?
    end

    def name_near?(form, known)
      %w[last_name first_name].all? { |field| form[field] && known[field] && near?(field, form[field], known[field]) }
    end

    # The same date of birth, email or phone; or exactly the same name and one of them close.
    def same_detail?(form, known)
      details = %w[birth_date email phone].select { |field| form[field] && known[field] }
      return true if details.any? { |field| signs(field, form[field]) == signs(field, known[field]) }

      same_name = %w[last_name first_name].all? { |field| signs(field, form[field]) == signs(field, known[field]) }
      same_name && details.any? { |field| near?(field, form[field], known[field]) }
    end

    def near?(field, one, other)
      one, other = [ one, other ].map { |text| signs(field, text) }
      # Two signs out of four make another word: no more than one in five.
      limit = [ NEAR[field], (other.split("@").first.to_s.size / 5.0).ceil ].min
      (one.size - other.size).abs <= limit && DidYouMean::Levenshtein.distance(one, other) <= limit
    end

    def signs(field, text)
      case field
      when "email" then text.to_s.downcase
      when "birth_date", "phone" then text.to_s.delete("^0-9")
      else I18n.transliterate(text.to_s).downcase.delete("^a-z")
      end
    end

    def values(row)
      { "last_name" => row.last_name, "first_name" => row.first_name, "birth_date" => row.birth_date&.strftime("%d/%m/%Y"),
        "email" => row.email, "phone" => Contact.phone(row.phone) }.compact_blank
    end
  end
end
