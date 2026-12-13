# frozen_string_literal: true

module Admin
  # Ce qu'il faut pour créer une fiche, quel que soit l'écran (accueil, liste des membres) : nom, prénom
  # et date de naissance, comme pour adhérer (docs/domain/business_logic.md §1). Email et téléphone sont
  # facultatifs ; sans eux rien ne signale un doublon, d'où la comparaison avec les fiches existantes.
  module NewPersonRules
    extend ActiveSupport::Concern

    included do
      with_options if: :new_person? do
        validates :first_name, :last_name, :birth_date, presence: true
        validate :person_not_already_known
      end
    end

    private

    def new_person?
      true
    end

    def person_not_already_known
      return if first_name.blank? || last_name.blank? || birth_date.blank?
      return if Person.active.same_identity(first_name, last_name, birth_date).empty?

      errors.add(:base, I18n.t("admin.new_person_rules.already_known", name: "#{first_name} #{last_name}".squish))
    end
  end
end
