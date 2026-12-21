# frozen_string_literal: true

require "net/http"

module Intake
  # Looks the addresses up in the national address base, the service the website already uses to complete them.
  # Only the address, postal code and town leave this computer: no name, no number, no contact. The answers are kept
  # in a file, so that each address is asked once.
  class AddressBook
    URL = "https://api-adresse.data.gouv.fr/search/"
    THREADS = 4
    # Below, the service found nothing alike. Above, a person still decides: "chemin de la Gare" gets
    # "chemin de la Save" with 0.71, hardly less than a true correction.
    LIKENESS = 0.65
    TYPES = {
      "r" => "rue", "av" => "avenue", "ave" => "avenue", "bd" => "boulevard", "bld" => "boulevard", "ch" => "chemin", "che" => "chemin",
      "all" => "allee", "imp" => "impasse", "pl" => "place", "rte" => "route", "sq" => "square", "fg" => "faubourg"
    }.freeze
    Official = Struct.new(:address, :postal_code, :city, keyword_init: true) do
      def to_s = "#{address}, #{postal_code} #{city}"
    end

    attr_reader :error

    def initialize(path)
      @path = Pathname(path)
      @answers = @path.exist? ? JSON.parse(@path.read) : {}
    end

    # Asks for the addresses not known yet. Without a network, the forms are simply not compared.
    def prepare(forms)
      queue = forms.filter_map { |form| question(form) }.uniq.reject { |question| answers.key?(question) }
      return if queue.empty?

      @error = nil
      found = queue.each_slice((queue.size / THREADS.to_f).ceil).map { |part| Thread.new { part.to_h { |question| [ question, error ? nil : ask(question) ] } } }
                   .map(&:value).reduce(:merge).compact
      @answers = answers.merge(found)
      Sheet.save(path, JSON.generate(answers))
    end

    # The same address, only written otherwise: takes the official writing. Nothing else is ever changed here.
    def tidy(form)
      official = official(form)
      return unless official && same?(form, official)

      answer = answers[question(form)]
      form["address"] = official.address
      form["city"] = official.city
      answers[question(form)] ||= answer
    end

    # Another address, close enough to be the right one: for a person to choose.
    def suggestion(form)
      official = official(form)
      official if official && !same?(form, official)
    end

    def unknown?(form) = answers.key?(question(form)) && official(form).nil?

    private

    attr_reader :path, :answers

    # nil for what cannot be looked up: no address, or not a French one.
    def question(form)
      return unless form["address"] && form["postal_code"].to_s.match?(/\A\d{5}\z/)

      [ form["address"], form["postal_code"], form["city"] ].compact.join(" ")
    end

    def official(form)
      answer = answers[question(form)]
      return unless answer && answer["score"].to_f >= LIKENESS

      Official.new(address: writing(answer["name"]), postal_code: answer["postcode"], city: answer["city"])
    end

    # "12bis Rue du Taur" => "12 bis rue du Taur", like the addresses of the spreadsheet.
    def writing(name)
      name.sub(/\A(\d+)([a-z]+)\b/i, '\1 \2').sub(/\A((?:\d+ (?:[a-z]+ )?)?)(\p{Lu}\p{Ll}+)(?= )/) { "#{$1}#{$2.downcase}" }
    end

    def same?(form, official)
      form["postal_code"] == official.postal_code && words(form["address"]) == words(official.address) && words(form["city"]) == words(official.city)
    end

    def words(text)
      I18n.transliterate(text.to_s).downcase.gsub(/(\d)([a-z])/, '\1 \2').scan(/[a-z0-9]+/).map { |word| TYPES.fetch(word, word) }
    end

    # {} when the service knows nothing of the kind, nil when it does not answer.
    def ask(question)
      uri = URI(URL)
      uri.query = URI.encode_www_form(q: question, limit: 1)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 4, read_timeout: 8) { |http| http.get(uri.request_uri) }
      raise IOError, "answered #{response.code}" unless response.code.to_i == 200

      JSON.parse(response.body)["features"].to_a.first.to_h.fetch("properties", {}).slice("name", "postcode", "city", "score")
    rescue SocketError, SystemCallError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse, JSON::ParserError => e
      @error = "#{e.class}: #{e.message}"
      nil
    end
  end
end
