# frozen_string_literal: true

module Exports
  # Le tableur des adhérents, dans les colonnes et l'ordre que lit l'import (Imports::MemberRow::KEYS) :
  # une ligne par adhésion Cirque, avec le numéro de son année et son paiement. Sert à reconstruire une base
  # vide (staging → production) ou de base au tableur de l'année suivante. Au réimport, un numéro déjà
  # connu reste « déjà importé » : les corrections se font sur la fiche, pas par le fichier.
  # En-têtes : ceux du tableur, pas des clés techniques ; l'import lit par position, sauf les contacts d'urgence.
  class MemberSheet < Base
    export_version 1
    period_on Membership, :started_at

    CIRCUS = "Cirque"
    PAYMENT_METHOD_LABELS = {
      "cash" => "Espèces", "cheque" => "Chèque", "card" => "Carte", "transfer" => "Virement", "offered" => "Offert",
      "unknown" => "Inconnu"
    }.freeze

    VALUES = {
      row_index: ->(_membership) { row_count + 1 },
      member_number: ->(membership) { number_of(membership) },
      last_name: ->(membership) { membership.person.last_name },
      first_name: ->(membership) { membership.person.first_name },
      birth_date: ->(membership) { sheet_date(membership.person.birth_date) },
      address: ->(membership) { membership.person.address },
      zip_code: ->(membership) { membership.person.zip_code },
      town: ->(membership) { membership.person.town },
      phone: ->(membership) { membership.person.phone },
      email: ->(membership) { membership.person.email },
      occupation: ->(membership) { membership.person.occupation },
      specialty: ->(membership) { membership.person.specialty },
      image_rights: ->(membership) { yes_no(membership.person.image_rights) },
      newsletter: ->(membership) { yes_no(@subscribed_emails.include?(membership.person.email)) },
      get_involved: ->(membership) { yes_no(membership.person.get_involved) },
      amount: ->(membership) { sheet_amount(amount_cents(membership)) },
      payment_method: ->(membership) { payment_method_label(@lines[membership.id]&.payment) },
      payment_date: ->(membership) { sheet_date(@lines[membership.id]&.payment&.created_at) },
      emergency_contact_name: ->(membership) { membership.person.emergency_contact_name },
      emergency_contact_phone: ->(membership) { membership.person.emergency_contact_phone },
      reduced_rate_reason: ->(membership) { membership.person.reduced_rate_reason if membership.person.reduced_rate_eligible? }
    }.freeze

    Imports::MemberRow::KEYS.each { |key| column(key, &VALUES.fetch(key)) }

    def self.headers = Imports::MemberRow::SHEET_HEADERS.values_at(*Imports::MemberRow::KEYS)

    private

    # Une adhésion en attente n'est pas encore une ligne du tableur.
    def scope
      Membership.where.not(status: :pending).opening_training
                .preload(:membership_type, person: :member_number_histories)
    end

    # Paiements réussis seulement : un paiement annulé ou en attente n'est pas de l'argent reçu.
    def preload(batch)
      @lines = PaymentLine.joins(:payment).merge(Payment.success).where(item_type: "Membership", item_id: batch.map(&:id))
                          .includes(:payment).index_by(&:item_id)
      emails = batch.filter_map { |membership| membership.person.email }
      @subscribed_emails = NewsletterSubscriber.subscribed.where(email: emails).pluck(:email).to_set
    end

    # Le numéro change à chaque année civile d'adhésion : le numéro Cirque de l'année où l'adhésion commence
    # (pas un numéro Basique de la même année, avant un passage au Cirque). Plusieurs numéros Cirque la même
    # année (allers-retours Basique/Cirque, reprise après expiration) : celui en cours, sinon le dernier attribué.
    def number_of(membership)
      person = membership.person
      year = membership.started_at.year
      numbers = person.member_number_histories.select { |history| history.year == year && history.membership_type == CIRCUS }
      numbers.max_by { |history| [ history.replaced_at ? 0 : 1, history.assigned_at ] }&.member_number ||
        (person.member_number if MemberNumbers::Policy.parse(person.member_number)&.values_at(:year, :type) == [ year.to_s, CIRCUS ])
    end

    # Une adhésion offerte garde le prix de son tarif, avec la méthode « Offert » : le réimport retrouve le
    # tarif et enregistre une adhésion offerte, pas de l'argent reçu.
    def amount_cents(membership)
      line = @lines[membership.id]
      line&.payment&.offered? ? membership.membership_type.price_cents : line&.amount_cents
    end

    def sheet_date(value) = value&.to_date&.strftime("%d/%m/%Y")

    def yes_no(value) = value ? "oui" : "non"

    # « 10 » ou « 19,99 », comme dans le tableur.
    def sheet_amount(cents)
      return if cents.nil?

      (cents % 100).zero? ? (cents / 100).to_s : format("%.2f", cents / 100.0).tr(".", ",")
    end

    def payment_method_label(payment)
      return if payment.nil?

      PAYMENT_METHOD_LABELS.fetch(payment.payment_method, payment.payment_method)
    end
  end
end
