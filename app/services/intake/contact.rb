# frozen_string_literal: true

module Intake
  # Writes what was read the way the members' records hold it, and spots a mistyped email provider. The dotted lines
  # printed to write on often come along with the words.
  module Contact
    PROVIDERS = %w[
      gmail.com hotmail.com hotmail.fr outlook.com outlook.fr live.fr live.com msn.com yahoo.com yahoo.fr ymail.com orange.fr wanadoo.fr free.fr
      sfr.fr neuf.fr bbox.fr laposte.net protonmail.com proton.me icloud.com me.com mailo.com gmx.fr gmx.com riseup.net
    ].freeze
    # These have one ending only.
    SINGLE = { "gmail" => "gmail.com", "laposte" => "laposte.net", "icloud" => "icloud.com", "orange" => "orange.fr", "wanadoo" => "wanadoo.fr" }.freeze

    DOTS = /(?:[.·_]\s*){2,}|…/

    module_function

    # "..J.o.n.g.l.e.r.i.e....." => "Jonglerie". "Étudiant.e" and "J.P. Martin" keep their dots.
    def text(written)
      words = written.to_s.gsub(DOTS, " ").gsub(/(?<!\p{L})(?:\p{L}[.·]){3,}\p{L}?(?!\p{L})/) { |word| word.delete(".·") }
      words.squish.gsub(/\A[ .·_:-]+|[ .·_:-]+\z/, "").presence
    end

    # "..29 - 07 - 1980..." => "29/07/1980". What is not a date stays as it is, for the check to report.
    def date(written)
      return written if written.to_s.match?(/\A\d{4}-\d{1,2}-\d{1,2}\z/)

      parts = written.to_s.match(/(?<!\d)(\d{1,2})\D{1,3}(\d{1,2})\D{1,3}(\d{4}|\d{2})(?!\d)/)
      (parts && Imports::MemberRow.parse_date(parts.captures.join("/"))&.strftime("%d/%m/%Y")) || written
    end

    def postal_code(written) = written.to_s.delete("^0-9").then { |digits| digits.size == 5 ? digits : text(written) }

    # "06.12.34.56.78", "+33 6 12 34 56 78" => "06 12 34 56 78". A foreign or incomplete number stays as it is.
    def phone(text)
      digits = text.to_s.delete("^0-9+").sub(/\A(?:\+|00)33(?:0(?=\d{9}\z))?(?=\d{9}\z)/, "0")
      digits.match?(/\A0\d{9}\z/) ? digits.scan(/../).join(" ") : text
    end

    # What no email can hold: spaces, accents, capitals, a comma for a dot, a dot next to the @ or at the end.
    def email(text)
      return text unless text.to_s.include?("@")

      I18n.transliterate(text.gsub(/(?:\.\s*){3,}|…/, "")).downcase.delete(" ").tr(",", ".").gsub(/\.{2,}/, ".").gsub(/\.?@\.?/, "@").gsub(/\A\.|\.\z/, "")
    end

    # "lea@gmial.com" => "lea@gmail.com". For a person to accept: a rare provider may well exist.
    def email_suggestion(text, known: [])
      name, domain = text.to_s.split("@", 2)
      return if domain.blank? || domain.in?(PROVIDERS) || domain.in?(known)

      right = SINGLE[domain.split(".").first] || PROVIDERS.min_by { |provider| DidYouMean::Levenshtein.distance(domain, provider) }
      "#{name}@#{right}" if SINGLE.value?(right) && domain.start_with?(right.split(".").first) || DidYouMean::Levenshtein.distance(domain, right) <= 2
    end
  end
end
