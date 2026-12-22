# frozen_string_literal: true

require "csv"

module Imports
  # Une ligne du Google Sheet des adhérents, lue par position (COLUMNS) et normalisée.
  # Les valeurs brutes sont gardées telles quelles dans ImportRow#data pour le rapport et le ré-arbitrage.
  class MemberRow
    # Colonnes lues par position, pas par nom : le fichier a deux colonnes « N° adhérent » (numéro de
    # ligne et vrai numéro « 25C001 ») qui ne diffèrent que par un espace final.
    COLUMNS = {
      row_index: 0, member_number: 1, last_name: 2, first_name: 3, birth_date: 4, address: 5,
      zip_code: 6, town: 7, phone: 8, email: 9, occupation: 10, specialty: 11, image_rights: 12,
      newsletter: 13, get_involved: 14, amount: 15, payment_method: 16, payment_date: 17
    }.freeze

    # En-têtes du tableur, pour l'export au même format (Exports::MemberSheet) ; l'import ne les lit pas.
    SHEET_HEADERS = {
      row_index: "N°", member_number: "N° adhérent", last_name: "Nom", first_name: "Prénom", birth_date: "Naissance",
      address: "Adresse", zip_code: "CP", town: "Ville", phone: "Téléphone", email: "Email", occupation: "Profession",
      specialty: "Spécialité", image_rights: "Droit image", newsletter: "Newsletter", get_involved: "Implication",
      amount: "Montant", payment_method: "Méthode", payment_date: "Date paiement",
      emergency_contact_name: "Contact d'urgence", emergency_contact_phone: "Téléphone d'urgence",
      reduced_rate_reason: "Motif tarif réduit"
    }.freeze

    # Colonnes en plus, reconnues à leur en-tête et jamais à leur place : le Google Sheet a déjà d'autres
    # colonnes après la date de paiement (« Remarques »).
    OPTIONAL_KEYS = %i[emergency_contact_name emergency_contact_phone reduced_rate_reason].freeze
    KEYS = (COLUMNS.keys + OPTIONAL_KEYS).freeze

    # Protection contre les formules ajoutée par nos exports (« '+33… ») : retirée à la relecture.
    EXPORT_FORMULA_GUARD = /\A'(?=[=+\-@])/

    attr_reader :data

    # Google Sheets exporte parfois en tabulations et avec un BOM.
    def self.parse(content)
      text = content.dup.force_encoding("UTF-8").delete_prefix("﻿")
      separator = text.lines.first.to_s.include?("\t") ? "\t" : ","
      CSV.parse(text, headers: true, col_sep: separator, liberal_parsing: true)
    end

    def self.from_csv(csv_row)
      cells = COLUMNS.transform_values { |index| csv_row[index] }
      OPTIONAL_KEYS.each { |key| cells[key] = csv_row[SHEET_HEADERS.fetch(key)] }
      new(cells.transform_values { |cell| cell.to_s.strip.sub(EXPORT_FORMULA_GUARD, "").presence })
    end

    # Regex stricte plutôt que Date.strptime : %y de strptime avale « 2006 » en « 20 » (→ 2020).
    def self.parse_date(value)
      return nil if value.blank?

      day, month, year =
        case value
        when %r{\A(\d{1,2})/(\d{1,2})/(\d{4})\z} then [ $1, $2, $3 ].map(&:to_i)
        when %r{\A(\d{1,2})/(\d{1,2})/(\d{2})\z} then [ $1.to_i, $2.to_i, ($3.to_i >= 30 ? 1900 : 2000) + $3.to_i ]
        when %r{\A(\d{4})-(\d{1,2})-(\d{1,2})\z} then [ $3, $2, $1 ].map(&:to_i)
        else return nil
        end
      return nil unless (1900..Date.current.year).cover?(year)

      Date.new(year, month, day)
    rescue Date::Error
      nil
    end

    def initialize(data)
      @data = data.to_h.stringify_keys
    end

    %w[member_number first_name last_name address zip_code town occupation specialty
       emergency_contact_name emergency_contact_phone reduced_rate_reason].each do |key|
      define_method(key) { data[key] }
    end

    # Année du numéro d'adhérent (« 26C014 » → 2026) : le numéro change à chaque année civile d'adhésion.
    def number_year
      MemberNumbers::Policy.parse(member_number)&.dig(:year)&.to_i
    end

    def email
      data["email"]&.downcase
    end

    def phone
      data["phone"]
    end

    def birth_date
      parse_date(data["birth_date"])
    end

    # Vide est accepté (date inconnue) ; illisible ou impossible à la date du paiement, non.
    def birth_date_acceptable?
      data["birth_date"].blank? || Person.plausible_birth_date?(birth_date, on: payment_date)
    end

    def payment_date
      parse_date(data["payment_date"]) || Date.current
    end

    def payment_date_given? = parse_date(data["payment_date"]).present?

    # Un numéro « 25C… » se paie en 2025, ou en décembre 2024 pour un renouvellement anticipé.
    def payment_window
      Date.new(number_year - 1, 12, 1)..Date.new(number_year, 12, 31) if number_year
    end

    def amount_cents
      Priceable.euros_to_cents(data["amount"])
    end

    # nil quand le fichier ne le dit pas (« Autre », « ? », vide) : jamais deviné. « Inconnu », écrit exprès,
    # veut dire que plus personne ne le sait : le paiement est enregistré tel quel.
    def payment_method
      case data["payment_method"].to_s.downcase
      when /chèque|cheque|check/ then "cheque"
      when /carte|card|cb/ then "card"
      when /virement|transfer/ then "transfer"
      when /offert|offered/ then "offered"
      when /esp[èe]ce|cash|liquide/ then "cash"
      when /\Ainconnu/ then "unknown"
      end
    end

    %w[image_rights newsletter get_involved].each do |key|
      define_method(:"#{key}?") { data[key].to_s.downcase.in?(%w[oui yes 1 true x]) }
    end

    # « Non » écrit ; une case vide n'est pas un refus.
    def newsletter_refused? = data["newsletter"].to_s.downcase.in?(%w[non no 0 false])

    # Numéro réservé d'avance dans le tableur (« 26C325 », nom vide ou « ? ») : personne à importer.
    def empty?
      first_name.blank? && last_name.to_s.delete("?").blank? &&
        data.values_at("birth_date", "email", "phone", "amount", "payment_date").all?(&:blank?)
    end

    # Comparaison d'identité tolérante (accents, casse, espaces) pour reconnaître la même personne.
    def same_identity?(person)
      Person.identity_key(first_name, last_name) == Person.identity_key(person.first_name, person.last_name)
    end

    private

    def parse_date(value) = self.class.parse_date(value)
  end
end
