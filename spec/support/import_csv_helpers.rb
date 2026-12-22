# frozen_string_literal: true

require "csv"

# Builds a members CSV in the Google Sheet column order (Imports::MemberRow::COLUMNS).
module ImportCsvHelpers
  IMPORT_CSV_HEADER = "N°,N° adhérent,Nom,Prénom,Naissance,Adresse,CP,Ville,Téléphone,Email,Profession,Spécialité," \
                      "Droit image,Newsletter,Implication,Montant,Méthode,Date paiement,Contact d'urgence,Téléphone d'urgence,Motif tarif réduit"

  def import_csv_line(member_number: "25C001", last_name: "Dupont", first_name: "Alice", phone: "0600000000",
                      email: "alice@example.test", amount: "10", birth_date: "01/01/1990", payment_date: "10/08/2025",
                      payment_method: "Espèces", newsletter: "non", emergency_contact: [ "", "" ], reduced_rate_reason: "")
    # generate_line quote les cellules qui contiennent une virgule, comme l'export Google Sheets (« 19,99 »).
    CSV.generate_line([ "1", member_number, last_name, first_name, birth_date, "1 rue Test", "31000", "Toulouse",
                        phone, email, "", "", "non", newsletter, "non", amount, payment_method, payment_date, *emergency_contact, reduced_rate_reason ], row_sep: "")
  end

  def import_csv(*lines)
    ([ IMPORT_CSV_HEADER ] + lines).join("\n")
  end

  def create_import_run(csv, user:)
    ImportRun.create!(user: user, filename: "adherents.csv",
                      file: { io: StringIO.new(csv), filename: "adherents.csv", content_type: "text/csv" })
  end
end

RSpec.configure { |config| config.include ImportCsvHelpers }
