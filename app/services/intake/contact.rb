# frozen_string_literal: true

module Intake
  # Writes phones and emails the way the members' records hold them, and spots a mistyped email provider.
  module Contact
    PROVIDERS = %w[
      gmail.com hotmail.com hotmail.fr outlook.com outlook.fr live.fr live.com msn.com yahoo.com yahoo.fr ymail.com orange.fr wanadoo.fr free.fr
      sfr.fr neuf.fr bbox.fr laposte.net protonmail.com proton.me icloud.com me.com mailo.com gmx.fr gmx.com riseup.net
    ].freeze
    # These have one ending only.
    SINGLE = { "gmail" => "gmail.com", "laposte" => "laposte.net", "icloud" => "icloud.com", "orange" => "orange.fr", "wanadoo" => "wanadoo.fr" }.freeze

    module_function

    # "06.12.34.56.78", "+33 6 12 34 56 78" => "06 12 34 56 78". A foreign or incomplete number stays as it is.
    def phone(text)
      digits = text.to_s.delete("^0-9+").sub(/\A(?:\+|00)33(?:0(?=\d{9}\z))?(?=\d{9}\z)/, "0")
      digits.match?(/\A0\d{9}\z/) ? digits.scan(/../).join(" ") : text
    end

    # What no email can hold: spaces, accents, capitals, a comma for a dot, a dot next to the @ or at the end.
    def email(text)
      return text unless text.to_s.include?("@")

      I18n.transliterate(text).downcase.delete(" ").tr(",", ".").gsub(/\.{2,}/, ".").gsub(/\.?@\.?/, "@").gsub(/\A\.|\.\z/, "")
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
