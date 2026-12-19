# frozen_string_literal: true

module Admin
  # Ce qui manque à la fiche pour vendre une adhésion, à compléter sur place (accueil, fiche membre).
  # Rien ne s'affiche quand la fiche est complète pour `membership_types`. `prefix` : début du nom des champs.
  class MembershipRequirementsFieldsComponent < ViewComponent::Base
    I18N_SCOPE = "admin.membership_requirements_fields"
    INPUT = "mt-1 block w-full rounded-md border-gray-300 shadow-sm focus:border-brand-accent focus:ring-brand-accent"

    def initialize(person:, prefix:, membership_types:)
      @person = person
      @prefix = prefix
      @fields = People::MembershipRequirements.new(person).fields_to_ask(membership_types)
    end

    def render?
      fields.any?
    end

    private

    attr_reader :person, :prefix, :fields

    def input(field)
      options = { id: input_id(field), class: INPUT, autocomplete: "off", data: FormBuilder::IGNORE_PASSWORD_MANAGERS }
      case field
      when :birth_date then date_field_tag(name(field), nil, **options, max: Date.current)
      when :emergency_contact_phone then telephone_field_tag(name(field), nil, **options)
      else text_field_tag(name(field), nil, **options)
      end
    end

    def name(field)
      "#{prefix}[#{field}]"
    end

    def input_id(field)
      "#{field}_#{person.id}"
    end

    def contact?
      fields.intersect?(People::MembershipRequirements::CONTACT_FIELDS)
    end
  end
end
