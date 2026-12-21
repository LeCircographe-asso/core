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

    # nil si la ligne peut être créée, sinon [statut, message, ids des fiches concernées]. Statut :renewal :
    # même personne et numéro d'une autre année, l'adhésion s'ajoute à sa fiche (renew!). Rien n'est fusionné
    # sur une simple ressemblance : un doute devient un conflit à arbitrer.
    def classify
      return [ :ignored, I18n.t("imports.rows.empty") ] if row.empty?
      # Avant tout contrôle de valeur : une ligne déjà importée n'a plus rien à corriger, sauf si son numéro
      # est celui d'une autre personne (donné deux fois dans le fichier), qui manquerait alors sans bruit.
      if row.member_number && (owner = number_owner)
        return [ :duplicate, I18n.t("imports.rows.duplicate_number", number: row.member_number), [ owner.id ] ] if already_imported?(owner)

        return [ :error, I18n.t("imports.rows.number_of_someone_else", number: row.member_number, name: owner.full_name) ]
      end
      return [ :error, I18n.t("imports.rows.missing_name") ] if row.first_name.blank? || row.last_name.blank?
      return [ :error, I18n.t("imports.rows.missing_payment_date") ] unless row.payment_date_given?
      if (window = row.payment_window) && !window.cover?(row.payment_date)
        return [ :error, I18n.t("imports.rows.payment_date_out_of_range", date: I18n.l(row.payment_date), number: row.member_number,
                                                                            from: I18n.l(window.first), to: I18n.l(window.last)) ]
      end

      if (problem = value_problem)
        return [ :error, problem ]
      end

      matches = contact_matches.to_a
      same, others = matches.partition { |person| row.same_identity?(person) }
      return [ :conflict, I18n.t("imports.rows.shared_contact"), matches.map(&:id) ] if others.any?
      return [ :conflict, I18n.t("imports.rows.several_matches"), same.map(&:id) ] if same.many?
      return classify_known(same.first) if same.one?

      lookalikes = lookalike_people
      [ :conflict, I18n.t("imports.rows.lookalike"), lookalikes.map(&:id) ] if lookalikes.any?
    end

    # Valeur que le fichier ne donne pas clairement : à corriger, plutôt que d'enregistrer des espèces, une
    # adhésion sans paiement ou une fiche sans date de naissance.
    def value_problem
      raw = row.data
      return I18n.t("imports.rows.birth_date_invalid", value: raw["birth_date"]) unless row.birth_date_acceptable?
      return I18n.t("imports.rows.reduced_rate_reason_unknown", value: row.reduced_rate_reason, reasons: Person::REDUCED_RATE_REASONS.join(", ")) unless reason_known?
      return I18n.t("imports.rows.payment_method_unknown", value: raw["payment_method"].presence || "∅") unless row.payment_method

      I18n.t("imports.rows.amount_missing", value: raw["amount"].presence || "∅") unless row.amount_cents.positive? || offered?
    end

    # Classe puis écrit la ligne : [statut, message, ids des fiches concernées, fiche créée ou complétée].
    def import!
      status, message, person_ids = classify
      person =
        case status
        when nil then create_person!
        when :renewal then renew!(Person.find(person_ids.first))
        when :duplicate then (message = add_missing_reason(person_ids.first, message)) && nil
        end
      status = { nil => :created, renewal: :renewed }.fetch(status, status)
      message ||= I18n.t("imports.rows.renewed", year: row.number_year) if status == :renewed
      [ status, message, Array(person_ids), person ]
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, Error => e
      [ :error, e.message, [], nil ]
    end

    # drop_conflicting_contacts : arbitrage « créer sans l'email / le téléphone déjà pris » (ex. enfant inscrit
    # avec l'email du parent) ; le numéro d'adhérent reste celui du fichier.
    def create_person!(drop_conflicting_contacts: false)
      ActiveRecord::Base.transaction do
        # Datée du paiement du fichier, pas du jour de l'import : c'est ce qui construit l'historique.
        person = Person.create!(person_attributes(drop_conflicting_contacts).merge(created_at: row.payment_date))
        record_member_number(person)
        apply_newsletter_answer(person)
        add_membership(person)
        person
      end
    end

    # Renouvellement ou arbitrage « rattacher » : la personne existe déjà. On ajoute l'adhésion, son paiement
    # et le numéro de l'année ; la fiche garde le numéro le plus récent, quel que soit l'ordre des imports.
    def attach_to!(person)
      ActiveRecord::Base.transaction do
        declare_reduced_rate(person)
        track_current_number(person)
        record_member_number(person)
        apply_newsletter_answer(person)
        add_membership(person)
        rebuild_number_chain(person)
        date_from_first_payment(person)
      end
      person
    end
    alias renew! attach_to!

    private

    attr_reader :row, :recorded_by

    # Le choix le plus récent compte, sur le papier ou sur le site : « Oui » inscrit, « Non » désinscrit, vide ne
    # change rien. Un formulaire plus ancien qu'une adhésion déjà en base ne change rien non plus.
    def apply_newsletter_answer(person)
      return if person.email.blank? || person.memberships.exists?(created_at: (row.payment_date + 1).beginning_of_day..)

      subscriber = NewsletterSubscriber.find_by(email: person.email)
      subscriber&.update!(person:) if subscriber && subscriber.person.nil?
      return if subscriber && !chosen_before_this_form?(subscriber)

      if row.newsletter? && !subscriber&.subscribed?
        subscriber ||= NewsletterSubscriber.new(email: person.email, person:, source: "import")
        subscriber.update!(subscribed: true, subscribed_at: row.payment_date, unsubscribed_at: nil)
      elsif row.newsletter_refused? && subscriber&.subscribed?
        subscriber.update!(subscribed: false, unsubscribed_at: row.payment_date)
      end
    end

    # Sans origine : inscrit par un ancien import, daté du jour de l'import et non du formulaire.
    def chosen_before_this_form?(subscriber)
      return true if subscriber.subscribed? && subscriber.source.blank?

      chosen_at = subscriber.subscribed? ? subscriber.subscribed_at : subscriber.unsubscribed_at
      chosen_at.present? && chosen_at.to_date < row.payment_date
    end

    # Une seule information commune suffit : un nom ou un contact a pu être corrigé sur la fiche depuis.
    # Sans nom complet ni rien d'autre à comparer, rien ne dit que c'est quelqu'un d'autre.
    def already_imported?(owner)
      return true if row.same_identity?(owner)

      known = %i[birth_date email phone].filter_map { |field| [ row.public_send(field), owner.public_send(field) ].then { |pair| pair if pair.all?(&:present?) } }
      known.any? { |value, stored| value == stored } || (known.empty? && (row.first_name.blank? || row.last_name.blank?))
    end

    # Le numéro est déjà connu, sur une fiche ou dans un historique : la ligne a déjà été importée.
    def number_owner
      Person.find_by(member_number: row.member_number) ||
        MemberNumberHistory.find_by(member_number: row.member_number)&.person
    end

    # Même personne : sans numéro on ne peut pas trancher (doublon) ; un numéro d'une année déjà couverte
    # est ambigu (deuxième adhésion la même année ?) ; sinon c'est un renouvellement.
    def classify_known(person)
      return [ :duplicate, I18n.t("imports.rows.duplicate_person"), [ person.id ] ] if row.member_number.blank?
      # Numéro illisible : impossible de dater le renouvellement, on laisse l'admin trancher.
      return [ :conflict, I18n.t("imports.rows.unreadable_number", number: row.member_number), [ person.id ] ] unless row.number_year
      return [ :renewal, nil, [ person.id ] ] unless known_years(person).include?(row.number_year)

      [ :conflict, I18n.t("imports.rows.other_number", number: row.member_number), [ person.id ] ]
    end

    def known_years(person)
      numbers = person.member_number_histories.pluck(:member_number) << person.member_number
      numbers.compact.filter_map { |number| MemberNumbers::Policy.parse(number)&.dig(:year)&.to_i }
    end

    # Même nom et même date de naissance, contacts différents (email ou téléphone changé) : à arbitrer.
    def lookalike_people
      return [] unless row.birth_date

      Person.where(birth_date: row.birth_date).select { |person| row.same_identity?(person) }
    end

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
        emergency_contact_name: row.emergency_contact_name, emergency_contact_phone: row.emergency_contact_phone,
        member_number: row.member_number, **reduced_rate
      }
    end

    def reason_known? = row.reduced_rate_reason.nil? || row.reduced_rate_reason.in?(Person::REDUCED_RATE_REASONS)

    # Le motif du fichier, pour que l'accueil n'ait pas à le redemander. « Autre » exige une précision sur la fiche.
    def reduced_rate
      return {} unless row.reduced_rate_reason

      { reduced_rate_eligible: true, reduced_rate_reason: row.reduced_rate_reason, reduced_rate_proof: ("Import CSV" if row.reduced_rate_reason == "Autre") }
    end

    # Une ligne déjà importée par son numéro apporte encore le motif qui manque : le fichier peut être chargé à
    # nouveau quand un import plus ancien ne lisait pas cette colonne. Sans numéro, la ressemblance ne suffit pas.
    def add_missing_reason(person_id, message)
      return message unless row.member_number && reason_known? && reduced_rate.any?

      person = Person.find(person_id)
      return message if person.reduced_rate_eligible?

      person.update!(reduced_rate)
      "#{message} ; #{I18n.t('imports.rows.reduced_rate_reason_added', reason: row.reduced_rate_reason)}"
    end

    # Un motif déjà enregistré n'est jamais remplacé.
    def declare_reduced_rate(person)
      person.update!(reduced_rate) if reduced_rate.any? && !person.reduced_rate_eligible?
    end

    # Trace du numéro dès l'import (sinon la fiche a un numéro sans historique).
    def record_member_number(person)
      return if row.member_number.blank? || person.member_number_histories.exists?(member_number: row.member_number)

      parsed = MemberNumbers::Policy.parse(row.member_number)
      person.member_number_histories.create!(
        member_number: row.member_number, membership_type: parsed&.dig(:type) || "Cirque",
        year: parsed&.dig(:year)&.to_i || row.payment_date.year,
        notes: "Numéro d'adhérent initial (import CSV)", assigned_at: row.payment_date
      )
    end

    # Numéro courant sans historique (saisie ancienne) : on le trace avant de reconstruire la chaîne, sinon
    # un import d'une année plus ancienne pourrait le perdre. Daté de la première adhésion de son année.
    def track_current_number(person)
      number = person.member_number
      return if number.blank? || person.member_number_histories.exists?(member_number: number)

      parsed = MemberNumbers::Policy.parse(number)
      year = parsed&.dig(:year)&.to_i || person.created_at.year
      first_start = person.memberships.where(started_at: Date.new(year).all_year).minimum(:started_at)
      person.member_number_histories.create!(
        member_number: number, membership_type: parsed&.dig(:type) || "Cirque", year: year,
        notes: "Numéro antérieur non tracé — reconstitué lors d'un import", assigned_at: first_start || Date.new(year)
      )
    end

    # Chaîne des numéros dans l'ordre des dates : chaque numéro est « remplacé » à l'arrivée du suivant,
    # le plus récent reste le numéro courant de la fiche.
    def rebuild_number_chain(person)
      chain = person.member_number_histories.order(:assigned_at).to_a
      chain.each_with_index { |entry, index| entry.update!(replaced_at: chain[index + 1]&.assigned_at) }
      person.update!(member_number: chain.last.member_number) if chain.any?
    end

    # Le montant payé (7 € / 10 €) désigne le tarif Cirque, plein ou réduit ; à défaut, le moins cher. Le
    # fichier ne connaît que ces deux-là : un autre tarif au même prix ne doit pas les remplacer.
    def membership_type
      types = MembershipType.current_versions.joins(:membership_category, :rate)
                            .where(membership_categories: { key: "circus" }, rates: { key: %w[standard reduced] })
      types.find_by(price_cents: row.amount_cents) || types.order(:price_cents).first ||
        raise(Error, I18n.t("imports.rows.no_membership_type"))
    end

    def add_membership(person)
      type = membership_type
      started_at = membership_start(person)
      ended_at = started_at + 1.year
      membership = person.memberships.create!(membership_type: type, started_at: started_at, ended_at: ended_at,
                                               status: ended_at >= Date.current ? :active : :expired,
                                               created_at: row.payment_date)
      record_payment(person, membership, type)
    end

    # Comme au comptoir (Person#membership_purchase_kind, :renewal) : payé avant la fin de l'adhésion
    # précédente, le renouvellement démarre le lendemain de cette fin. Le paiement garde sa vraie date.
    def membership_start(person)
      previous_end = person.memberships.where(started_at: ...row.payment_date).where(ended_at: row.payment_date..).maximum(:ended_at)
      previous_end ? previous_end.to_date + 1 : row.payment_date
    end

    def offered? = row.payment_method == "offered"

    # Une fiche connue reçoit un paiement plus ancien (import d'une année passée) : elle date de ce paiement.
    def date_from_first_payment(person)
      return unless row.payment_date < person.created_at.to_date

      person.update_column(:created_at, row.payment_date) # rubocop:disable Rails/SkipsModelValidations
    end

    # « Offert » : le montant du fichier désigne le tarif, rien n'est encaissé (paiement offert à 0).
    def record_payment(person, membership, type)
      cents = offered? ? 0 : row.amount_cents
      result = People::PaymentRecorder.new(
        person: person, recorded_by_id: recorded_by.id, payment_method: row.payment_method, status: "success",
        total_cents: cents, notes: "Import CSV", offer_reason: ("Import CSV" if offered?),
        payment_lines: [ { item_type: "Membership", item_id: membership.id, amount_cents: cents, description: type.name } ]
      ).call
      raise Error, result.message unless result.success?

      # Pas de champ « date de paiement » : created_at porte la date réelle du fichier, pas celle de l'import.
      result.payment.update_column(:created_at, row.payment_date) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
