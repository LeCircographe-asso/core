# frozen_string_literal: true

module Admin
  module FrontDesk
    # Fiche créée au comptoir (docs/domain/happy_path_flows.md §8, D7) : le minimum pour vendre
    # et pointer (Admin::NewPersonRules). Le contact d'urgence d'un mineur n'est exigé qu'à la vente d'une
    # adhésion qui le demande (People::MembershipRequirements). Le reste se complète sur la fiche membre.
    class QuickPersonForm
      include ActiveModel::Model
      include ActiveModel::Attributes
      include NewPersonRules

      attribute :first_name, :string
      attribute :last_name, :string
      attribute :birth_date, :date
      # Coché par le bénévole quand la date de naissance n'est pas donnée ; la date l'emporte.
      attribute :is_minor, :boolean, default: false
      attribute :email, :string
      attribute :phone, :string
      attribute :emergency_contact_name, :string
      attribute :emergency_contact_phone, :string
      attribute :invite_account, :boolean, default: true

      attr_reader :person

      # Préremplit le nom depuis la recherche (« Prénom Nom… ») et le contact d'urgence depuis le payeur.
      def self.prefilled(query: nil, payer: nil)
        first_name, last_name = query.to_s.strip.split(/\s+/, 2)
        last_name, first_name = first_name, nil if last_name.nil?
        new(first_name: first_name, last_name: last_name,
            emergency_contact_name: payer&.full_name, emergency_contact_phone: payer&.phone)
      end

      def save
        return false unless valid?

        result = People::PersonCreator.new(attributes.except("invite_account", "confirm_namesake").symbolize_keys).call
        if result.success?
          @person = result.person
          return true
        end

        errors.add(:base, result.message)
        false
      end

      def minor?
        birth_date.present? ? Person.minor_birth_date?(birth_date) : is_minor
      end

      # Lien « Activer mon espace » (happy_path_flows.md §9) : adultes avec email ; un mineur s'invite
      # depuis sa fiche, après accord du responsable. Sans date de naissance, on ne sait pas : idem.
      def invite_account?
        invite_account && email.present? && birth_date.present? && !minor?
      end
    end
  end
end
