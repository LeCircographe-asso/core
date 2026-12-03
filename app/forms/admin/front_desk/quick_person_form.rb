# frozen_string_literal: true

module Admin
  module FrontDesk
    # Fiche créée au comptoir (docs/domain/happy_path_flows.md §8, D7) : le minimum pour vendre
    # et pointer. Le reste (adresse, tarif réduit hors mineur) se complète sur la fiche membre.
    class QuickPersonForm
      include ActiveModel::Model
      include ActiveModel::Attributes

      attribute :first_name, :string
      attribute :last_name, :string
      attribute :birth_date, :date
      attribute :email, :string
      attribute :phone, :string
      attribute :emergency_contact_name, :string
      attribute :emergency_contact_phone, :string
      attribute :invite_account, :boolean, default: true

      validates :first_name, :last_name, :birth_date, presence: true
      validate :birth_date_in_the_past
      validate :email_or_phone
      validate :emergency_contact_for_minor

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

        result = People::PersonCreator.new(attributes.except("invite_account").symbolize_keys).call
        if result.success?
          @person = result.person
          return true
        end

        errors.add(:base, result.message)
        false
      end

      def minor?
        Person.minor_birth_date?(birth_date)
      end

      # Lien « Activer mon espace » (happy_path_flows.md §9) : adultes avec email ; un mineur s'invite
      # depuis sa fiche, après accord du responsable.
      def invite_account?
        invite_account && email.present? && !minor?
      end

      private

      def birth_date_in_the_past
        errors.add(:birth_date, :invalid) if birth_date.present? && birth_date > Date.current
      end

      def email_or_phone
        return if email.present? || phone.present?

        errors.add(:base, I18n.t("admin.front_desk.quick_person_form.email_or_phone"))
      end

      def emergency_contact_for_minor
        return unless minor?
        return if emergency_contact_name.present? && emergency_contact_phone.present?

        errors.add(:base, I18n.t("admin.front_desk.quick_person_form.emergency_contact_required"))
      end
    end
  end
end
