# frozen_string_literal: true

module Admin
  # Ce qu'il faut pour créer une fiche, quel que soit l'écran (accueil, liste des membres) : nom et prénom,
  # comme pour l'adhésion simple (docs/domain/business_logic.md §1). Date de naissance, email et téléphone
  # sont facultatifs ; sans eux rien ne signale un doublon, d'où la comparaison avec les fiches existantes :
  # même nom et même date de naissance, refusé ; même nom quand une des deux dates manque, à confirmer
  # (`confirm_namesake`).
  module NewPersonRules
    extend ActiveSupport::Concern

    included do
      attribute :confirm_namesake, :boolean, default: false

      with_options if: :new_person? do
        validates :first_name, :last_name, presence: true
        validate :person_not_already_known
      end
    end

    # La case « créer quand même » n'apparaît que si la question se pose.
    def namesake_to_confirm?
      errors.of_kind?(:base, :namesake)
    end

    private

    def new_person?
      true
    end

    def person_not_already_known
      return if first_name.blank? || last_name.blank?

      namesakes = Person.active.same_name(first_name, last_name)
      if birth_date && namesakes.any? { |person| person.birth_date == birth_date }
        errors.add(:base, I18n.t("admin.new_person_rules.already_known", name: "#{first_name} #{last_name}".squish))
      elsif !confirm_namesake
        uncertain = birth_date ? namesakes.select { |person| person.birth_date.nil? } : namesakes
        return if uncertain.empty?

        people = uncertain.map { |person| namesake_label(person) }.to_sentence
        errors.add(:base, :namesake, message: I18n.t("admin.new_person_rules.namesake", people: people))
      end
    end

    def namesake_label(person)
      details = [ person.member_number.presence, (I18n.l(person.birth_date) if person.birth_date) ].compact
      details.any? ? "#{person.full_name} (#{details.join(', ')})" : person.full_name
    end
  end
end
