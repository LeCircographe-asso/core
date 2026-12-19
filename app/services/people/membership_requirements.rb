# frozen_string_literal: true

module People
  # Ce que la fiche doit contenir pour adhérer (docs/domain/business_logic.md §2) : selon le type
  # d'adhésion, la date de naissance et, pour un mineur, un contact d'urgence. Vérifié à la vente, donc
  # pour tous les écrans ; les fiches anciennes ou importées se complètent à ce moment-là (.complete).
  class MembershipRequirements
    CONTACT_FIELDS = %i[emergency_contact_name emergency_contact_phone].freeze
    FIELDS = [ :birth_date, *CONTACT_FIELDS ].freeze

    def self.validate!(person, membership_type)
      requirements = new(person)
      if membership_type.needs_birth_date? && requirements.birth_date_missing?
        raise I18n.t("services.errors.membership_needs_birth_date", name: person.full_name, type: membership_type.name)
      end
      return unless membership_type.minors_need_emergency_contact?
      return unless requirements.minor? && requirements.emergency_contact_missing?

      raise I18n.t("services.errors.membership_needs_emergency_contact", name: person.full_name, type: membership_type.name)
    end

    # Remplit ce qui manque sur la fiche, sans jamais remplacer une information existante ni enregistrer.
    def self.complete(person, details)
      details.to_h.symbolize_keys.slice(*FIELDS).each do |field, value|
        person[field] = value if person[field].blank? && value.present?
      end
    end

    def initialize(person)
      @person = person
    end

    # Champs à proposer à l'écran avant de vendre l'un de ces types.
    def fields_to_ask(membership_types)
      fields = []
      fields << :birth_date if birth_date_missing? && membership_types.any?(&:needs_birth_date?)
      return fields unless membership_types.any?(&:minors_need_emergency_contact?) && (birth_date_missing? || minor?)

      fields + CONTACT_FIELDS.select { |field| person[field].blank? }
    end

    def birth_date_missing?
      person.birth_date.blank?
    end

    # D'après la date : is_minor n'est recalculé qu'à l'enregistrement, il reste vrai après les 18 ans.
    def minor?
      Person.minor_birth_date?(person.birth_date)
    end

    def emergency_contact_missing?
      CONTACT_FIELDS.any? { |field| person[field].blank? }
    end

    private

    attr_reader :person
  end
end
