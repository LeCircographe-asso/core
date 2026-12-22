# frozen_string_literal: true

module Admin
  # Fiches à relire avant d'envoyer les adhérents en production : ce que l'import a laissé passer, ou que le
  # tableur ne disait pas. Rien n'est corrigé ici ; une fiche sort de la liste quand la donnée est corrigée.
  class PeopleReview
    IMPORT_NOTE = "Import CSV"
    # Du plus utile à régler au moins pressé : l'ordre de la page.
    ISSUES = %i[membership_without_payment birth_date_missing birth_date_implausible minor_without_contact no_contact import_method_unknown].freeze
    RECORD_ISSUES = %i[birth_date_missing birth_date_implausible minor_without_contact no_contact].freeze

    Issue = Data.define(:key, :date, :membership_id) do
      def on_record? = RECORD_ISSUES.include?(key)
    end
    Entry = Data.define(:person, :issues)
    Result = Data.define(:entries) do
      def total = entries.size

      # { problème => [[personne, détail], …] }, dans l'ordre de ISSUES, sans les problèmes absents.
      def groups
        pairs = entries.flat_map { |entry| entry.issues.map { |found| [ entry.person, found ] } }
        pairs.group_by { |_person, found| found.key }.sort_by { |key, _pairs| ISSUES.index(key) }.to_h
      end
    end

    def call
      people = Person.active.order(:last_name, :first_name, :id).to_a
      entries = people.filter_map do |person|
        issues = record_issues(person) + dated_issues(person)
        Entry.new(person:, issues:) if issues.any?
      end
      Result.new(entries:)
    end

    private

    def record_issues(person)
      phone_for_emergency = person.emergency_contact_phone.presence
      issues = [ birth_date_issue(person) ]
      if issues.none? && Person.minor_birth_date?(person.birth_date) && !(phone_for_emergency && person.emergency_contact_name.present?)
        issues << issue(:minor_without_contact)
      end
      issues << issue(:no_contact) if [ person.email, person.phone, phone_for_emergency ].all?(&:blank?)
      issues.compact
    end

    # Comparée à la création de la fiche (datée du premier paiement par l'import), pas à aujourd'hui.
    def birth_date_issue(person)
      return (issue(:birth_date_missing) if practising_ids.include?(person.id)) if person.birth_date.blank?

      issue(:birth_date_implausible, person.birth_date) unless Person.plausible_birth_date?(person.birth_date, on: person.created_at.to_date)
    end

    # Seule la pratique demande la date de naissance (People::MembershipRequirements).
    def practising_ids
      @practising_ids ||= Membership.opening_training.distinct.pluck(:person_id).to_set
    end

    def dated_issues(person)
      memberships_without_payment.fetch(person.id, []).map { |id, date| issue(:membership_without_payment, date, membership_id: id) } +
        guessed_cash_payments.fetch(person.id, []).map { |date| issue(:import_method_unknown, date) }
    end

    # Adhésions que le tableur exporte (Cirque, hors attente) sans paiement réussi. Une vente annulée n'en est pas une.
    def memberships_without_payment
      @memberships_without_payment ||= begin
        paid = PaymentLine.joins(:payment).merge(Payment.success).where(item_type: "Membership").select(:item_id)
        to_record = Membership.without_payment.ids.to_set
        Membership.where.not(status: %i[pending inactive]).where.not(id: paid).opening_training.order(:started_at).pluck(:person_id, :id, :started_at)
                  .group_by(&:first).transform_values { |rows| rows.map { |_person_id, id, date| [ (id if to_record.include?(id)), date.to_date ] } }
      end
    end

    # Avant le 2026-12-15, l'import comptait en espèces un mode de paiement absent ou inconnu. La ligne
    # d'import garde la valeur du fichier ; la note d'origine dit que personne n'a encore relu le paiement.
    def guessed_cash_payments
      @guessed_cash_payments ||= begin
        unknown = ImportRow.where.not(person_id: nil).filter_map do |row|
          member_row = Imports::MemberRow.new(row.data)
          [ row.person_id, member_row.payment_date ] if member_row.payment_method.nil?
        end.to_set
        Payment.success.cash.where(notes: IMPORT_NOTE, person_id: unknown.map(&:first)).pluck(:person_id, :created_at)
               .map { |person_id, created_at| [ person_id, created_at.to_date ] }
               .select { |payment| unknown.include?(payment) }.uniq
               .group_by(&:first).transform_values { |pairs| pairs.map(&:last).sort }
      end
    end

    def issue(key, date = nil, membership_id: nil) = Issue.new(key:, date:, membership_id:)
  end
end
