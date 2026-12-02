# frozen_string_literal: true

module Imports
  # Classe puis écrit une ligne d'import (lot 1, S2–S4). Le classement ne touche pas la base ; la création
  # (fiche + historique de numéro + newsletter + adhésion + paiement daté) se fait en une transaction.
  class MemberRowImporter
    class Error < StandardError; end

    def initialize(row:, recorded_by:)
      @row = row
      @recorded_by = recorded_by
    end

    # nil si la ligne peut être créée, sinon [statut, message, ids des fiches en collision].
    def classify
      return [ :error, I18n.t("imports.rows.missing_name") ] if row.first_name.blank? || row.last_name.blank?

      if row.member_number && (existing = Person.find_by(member_number: row.member_number))
        return [ :duplicate, I18n.t("imports.rows.duplicate_number", number: row.member_number), [ existing.id ] ]
      end

      matches = contact_matches.to_a
      return if matches.empty?

      same, others = matches.partition { |person| row.same_identity?(person) }
      if others.any?
        [ :conflict, I18n.t("imports.rows.shared_contact"), matches.map(&:id) ]
      elsif row.member_number.blank? || same.all? { |person| person.member_number.blank? }
        [ :duplicate, I18n.t("imports.rows.duplicate_person"), same.map(&:id) ]
      else
        [ :conflict, I18n.t("imports.rows.other_number", number: row.member_number), same.map(&:id) ]
      end
    end

    # drop_conflicting_contacts : arbitrage « créer sans l'email / le téléphone déjà pris » (ex. enfant inscrit
    # avec l'email du parent) ; le numéro d'adhérent reste celui du fichier.
    def create_person!(drop_conflicting_contacts: false)
      ActiveRecord::Base.transaction do
        person = Person.create!(person_attributes(drop_conflicting_contacts))
        record_member_number(person)
        NewsletterSubscriber.find_or_create_by(email: person.email) if row.newsletter? && person.email
        add_membership(person)
        person
      end
    end

    # Arbitrage « rattacher » : la personne existe déjà, on n'ajoute que l'adhésion et son paiement.
    def attach_to!(person)
      ActiveRecord::Base.transaction { add_membership(person) }
      person
    end

    private

    attr_reader :row, :recorded_by

    def contact_matches
      scope = Person.none
      scope = scope.or(Person.where(email: row.email)) if row.email
      scope = scope.or(Person.where(phone: row.phone)) if row.phone
      scope
    end

    def person_attributes(drop_conflicting_contacts)
      email = row.email
      phone = row.phone
      if drop_conflicting_contacts
        email = nil if email && Person.exists?(email: email)
        phone = nil if phone && Person.exists?(phone: phone)
      end

      {
        first_name: row.first_name, last_name: row.last_name, email: email, phone: phone, birth_date: row.birth_date,
        address: row.address, zip_code: row.zip_code, town: row.town, occupation: row.occupation,
        specialty: row.specialty, image_rights: row.image_rights?, get_involved: row.get_involved?,
        member_number: row.member_number
      }
    end

    # Trace du numéro dès l'import (sinon la fiche a un numéro sans historique).
    def record_member_number(person)
      return if row.member_number.blank?

      parsed = MemberNumberManagement::Policy.parse(row.member_number)
      person.member_number_histories.create!(
        member_number: row.member_number, membership_type: parsed&.dig(:type) || "Cirque",
        year: parsed&.dig(:year)&.to_i || row.payment_date.year,
        notes: "Numéro d'adhérent initial (import CSV)", assigned_at: row.payment_date
      )
    end

    # Le montant payé (7 € / 10 €) désigne le tarif Cirque ; à défaut, le moins cher.
    def membership_type
      types = MembershipType.circus_types.current_versions
      types.find_by(price_cents: row.amount_cents) || types.order(:price_cents).first ||
        raise(Error, I18n.t("imports.rows.no_membership_type"))
    end

    def add_membership(person)
      type = membership_type
      ended_at = row.payment_date + 1.year
      membership = person.memberships.create!(membership_type: type, started_at: row.payment_date, ended_at: ended_at,
                                               status: ended_at >= Date.current ? :active : :expired)
      record_payment(person, membership, type) if row.amount_cents.positive?
    end

    def record_payment(person, membership, type)
      result = People::PaymentRecorder.new(
        person: person, recorded_by_id: recorded_by.id, payment_method: row.payment_method, status: "success",
        total_cents: row.amount_cents, notes: "Import CSV",
        payment_lines: [ { item_type: "Membership", item_id: membership.id, amount_cents: row.amount_cents, description: type.name } ]
      ).call
      raise Error, result.message unless result.success?

      # Pas de champ « date de paiement » : created_at porte la date réelle du fichier, pas celle de l'import.
      result.payment.update_column(:created_at, row.payment_date) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
