# frozen_string_literal: true

# Numéros d'adhérent (format YYTNNN) : génération, première assignation, réémission
# à la reprise d'adhésion. Les règles de format vivent dans Policy ; le changement
# manuel et la suggestion admin dans MemberNumbers::Changer / MemberNumbers::Suggester.
module MemberNumbers
  # Génère un numéro d'adhérent unique selon le format YYTNNN. `in_year` : l'année du cycle
  # d'adhésion (par défaut l'année en cours).
  def self.generate(membership_type = "U", in_year: Date.current.year)
    loop do
      # Format: YYTNNN (ex: 25C001, 25U400)
      year = in_year.to_s.last(2) # 2025 -> 25
      type_code = Policy.type_code_for(membership_type)

      # Chercher le dernier numéro pour cette année et ce type
      # Utiliser l'historique ET les numéros actuels pour éviter les conflits
      pattern = "#{year}#{type_code}%"

      # Numéros actuels
      current_numbers = Person.where("member_number LIKE ?", pattern)
                              .pluck(:member_number)
                              .map { |num| num.gsub(/^\d{2}[CU]/, "").to_i }

      # Numéros dans l'historique
      history_numbers = MemberNumberHistory.where("member_number LIKE ?", pattern)
                                           .pluck(:member_number)
                                           .map { |num| num.gsub(/^\d{2}[CU]/, "").to_i }

      # Prendre le maximum entre les deux
      last_number = (current_numbers + history_numbers).max || 0

      new_number = last_number + 1

      # Déterminer le padding selon le nombre de chiffres nécessaires
      # Actuellement 3 chiffres (001-999), extensible à 4 ou 5
      padding = new_number > 999 ? 4 : 3
      padding = 5 if new_number > 9999 # Pour la scalabilité future

      member_number = "#{year}#{type_code}#{new_number.to_s.rjust(padding, '0')}"

      # Vérifier l'unicité dans les deux tables
      break member_number unless Person.exists?(member_number: member_number) ||
                                 MemberNumberHistory.exists?(member_number: member_number)
    end
  end

  # Assigne un numéro d'adhérent à une Person
  def self.assign(person, membership_type = nil)
    return person.member_number if person.member_number.present?

    # Déterminer le type d'adhésion
    if membership_type.nil?
      # Chercher l'adhésion active la plus récente
      active_membership = person.memberships.active.order(:created_at).last
      membership_type = if active_membership
                          # Utiliser la catégorie pour déterminer le type
                          case active_membership.membership_type.category
                          when "circus"
                            "CIRQUE"
                          when "basic"
                            "BASIQUE"
                          else
                            "BASIQUE" # Par défaut
                          end
      else
                          # Par défaut, utiliser 'U' (Basique) si pas d'adhésion
                          "U"
      end
    end

    # Générer le nouveau numéro
    new_number = generate(membership_type)

    # Contourner la validation d'adhésion pour l'assignation du numéro
    person.skip_membership_validation = true
    person.update!(member_number: new_number)

    # Normaliser le type d'adhésion pour l'historique
    normalized_type = Policy.type_label_for(membership_type)

    # Créer l'historique
    person.member_number_histories.create!(
      member_number: new_number,
      membership_type: normalized_type,
      year: Date.current.year,
      notes: "Numéro d'adhérent initial",
      assigned_at: Time.current
    )

    person.member_number
  end

  # Réémet un numéro d'adhérent lors d'une reprise d'adhésion : contrairement à
  # .assign (première assignation), la Person a déjà un numéro — on le
  # remplace et on trace le changement, sur le même modèle que
  # People::MembershipUpgrader#handle_member_number_change!.
  # `year` : l'année du cycle d'adhésion, celle où l'export (Exports::MemberSheet) cherche le numéro.
  def self.reissue!(person, membership_type:, recorded_by:, reason: nil, year: Date.current.year)
    old_number = person.member_number
    new_number = generate(membership_type, in_year: year)

    close_out_previous!(person, old_number) if old_number.present?

    type_label = Policy.type_label_for(membership_type)
    person.member_number_histories.create!(
      member_number: new_number,
      membership_type: type_label,
      year: year,
      notes: "#{reason || "Reprise d'adhésion #{type_label}"} — enregistré par #{recorded_by.email}",
      assigned_at: Time.current
    )

    person.skip_membership_validation = true
    person.update!(member_number: new_number)

    new_number
  end

  # Ferme l'entrée d'historique du numéro qu'on remplace. Beaucoup de personnes ont
  # un member_number posé hors du suivi historique (import CSV, saisie initiale
  # antérieure à member_number_histories) : #where(...).first renvoyait alors nil et
  # .reissue! perdait silencieusement la trace du numéro d'avant la
  # reprise. On reconstitue donc une entrée déjà close si aucune n'existe.
  def self.close_out_previous!(person, old_number)
    history = person.member_number_histories.where(member_number: old_number).order(:id).last

    if history
      history.mark_as_replaced! if history.current?
      return
    end

    parsed = Policy.parse(old_number)
    person.member_number_histories.create!(
      member_number: old_number,
      membership_type: parsed&.dig(:type) || "Basique",
      year: parsed&.dig(:year)&.to_i || person.created_at.year,
      notes: "Numéro antérieur non tracé (import ou saisie initiale) — reconstitué lors du changement de numéro",
      assigned_at: person.created_at,
      replaced_at: Time.current
    )
  end

  def self.parse(member_number)
    Policy.parse(member_number)
  end

  def self.valid_format?(member_number)
    Policy.valid_format?(member_number)
  end

  private_class_method :close_out_previous!
end
